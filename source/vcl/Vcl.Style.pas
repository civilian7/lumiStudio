/// <summary>
///   CSS-like 스타일 시스템 — 해석된 스타일 모델 + 값 파서.
///   TResolvedStyle 레코드로 컨트롤 상태별 시각 속성을 표현하고,
///   ParseColorValue / MergeStyle 로 CSS 캐스케이드를 지원한다.
///   TStyleSheet 로 CSS-like 텍스트를 파싱해 규칙 목록을 얻는다.
/// </summary>
unit Vcl.Style;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.UITypes,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.UITypes;
{$ENDREGION}

const
  /// <summary>명시적 transparent 센티넬(미설정 clNone 과 구분). 그리지 않음을 의미.</summary>
  STYLE_TRANSPARENT = TColor($FE000001);

type
  /// <summary>컨트롤 상태 — 스타일 우선순위 결정에 사용.</summary>
  TControlStyleState = (
    ssNormal,
    ssHover,
    ssFocus,
    ssPressed,
    ssDisabled,
    ssChecked,
    ssSelected
  );

  /// <summary>
  ///   단일 상태에 대한 해석된 스타일 값 집합.
  ///   각 필드의 '미설정' 센티넬: 색 = clNone, 정수/실수 = 음수(미설정), 문자열 = ''.
  /// </summary>
  TResolvedStyle = record
    /// <summary>배경색. clNone = 미설정.</summary>
    Bg: TColor;
    /// <summary>Bg 가 token(...) 으로 지정된 경우의 토큰 이름. '' = 미사용.</summary>
    BgToken: string;
    /// <summary>전경(텍스트)색. clNone = 미설정.</summary>
    Fg: TColor;
    /// <summary>Fg 가 token(...) 으로 지정된 경우의 토큰 이름. '' = 미사용.</summary>
    FgToken: string;
    /// <summary>테두리 색. clNone = 미설정.</summary>
    BorderColor: TColor;
    /// <summary>BorderColor 가 token(...) 으로 지정된 경우의 토큰 이름. '' = 미사용.</summary>
    BorderColorToken: string;
    /// <summary>테두리 두께(픽셀). < 0 = 미설정.</summary>
    BorderWidth: Single;
    /// <summary>모서리 반지름(픽셀). < 0 = 미설정.</summary>
    Radius: Integer;
    /// <summary>폰트명. '' = 미설정.</summary>
    FontName: string;
    /// <summary>폰트 크기(pt). < 0 = 미설정.</summary>
    FontSize: Integer;
    /// <summary>폰트 스타일(Bold/Italic 등).</summary>
    FontStyle: TFontStyles;
    /// <summary>FontStyle 이 명시적으로 설정됐는지 여부.</summary>
    FontStyleSet: Boolean;
    /// <summary>안쪽 여백 — 왼쪽. < 0 = 미설정.</summary>
    PadLeft: Integer;
    /// <summary>안쪽 여백 — 위쪽. < 0 = 미설정.</summary>
    PadTop: Integer;
    /// <summary>안쪽 여백 — 오른쪽. < 0 = 미설정.</summary>
    PadRight: Integer;
    /// <summary>안쪽 여백 — 아래쪽. < 0 = 미설정.</summary>
    PadBottom: Integer;
    /// <summary>text-align: 0 = start(left), 1 = center, 2 = end(right). < 0 = 미설정.</summary>
    TextAlign: Integer;
    /// <summary>opacity: 0.0 ~ 1.0. < 0 = 미설정.</summary>
    Opacity: Single;
    /// <summary>caret-color. clNone = 미설정.</summary>
    CaretColor: TColor;
    /// <summary>cursor: CSS 이름(pointer, text, ...). '' = 미설정.</summary>
    CursorName: string;
    /// <summary>Bg 가 컨트롤 자신의 Style 이나 상태 규칙(<c>:disabled</c> 등)에서 왔다 — 코드가 정한 <c>Color</c> 보다 위다.</summary>
    BgOverChosen: Boolean;
    /// <summary>Fg 가 그렇다 — 코드가 정한 <c>Font.Color</c> 보다 위다.</summary>
    FgOverChosen: Boolean;
    /// <summary>Bg 를 앱의 CSS 나 컨트롤의 Style 이 정했다 — 라이브러리의 시트에서 온 것이 아니다.</summary>
    BgAuthored: Boolean;
    /// <summary>Fg 가 그렇다.</summary>
    FgAuthored: Boolean;
  end;

  /// <summary>단순 셀렉터 — 타입명·클래스·부분·상태의 조합.</summary>
  TSelector = record
    /// <summary>컨트롤 타입명(예: 'TButton'). '' = 임의 타입.</summary>
    TypeName: string;
    /// <summary>스타일 클래스명(예: 'primary'). '' = 임의 클래스.</summary>
    StyleClass: string;
    /// <summary>
    ///   부분(part) 이름. `TypeName::PartName` 형태로 CSS `::part()` 와 같은 개념이다
    ///   (예: 'line'·'header'·'bar'). '' = 컨트롤 프레임 자체(부분 아님).
    ///   부분 있는 규칙과 없는 규칙은 서로 적용 대상이 겹치지 않는다 — 정확히 일치할 때만 매칭된다.
    /// </summary>
    PartName: string;
    /// <summary>대상 상태.</summary>
    State: TControlStyleState;
  end;

  /// <summary>셀렉터 + 스타일 값 + 소스 순서를 담는 규칙.</summary>
  TStyleRule = record
    /// <summary>셀렉터.</summary>
    Sel: TSelector;
    /// <summary>파싱된 스타일 값.</summary>
    Style: TResolvedStyle;
    /// <summary>소스 순서(동순위 tie-break용).</summary>
    Order: Integer;
  end;

  /// <summary>CSS-like 텍스트를 파싱해 TStyleRule 목록을 관리하는 클래스.</summary>
  TStyleSheet = class
  private
    FRules: TList<TStyleRule>;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>CSS-like 텍스트를 파싱해 규칙 리스트를 채운다(기존 규칙 대체).</summary>
    /// <param name="ACss">파싱할 CSS-like 텍스트.</param>
    procedure Parse(const ACss: string);
    /// <summary>파싱된 스타일 규칙 목록.</summary>
    property Rules: TList<TStyleRule> read FRules;
  end;

  /// <summary>
  ///   폼 단위 스타일 스코프 인터페이스. 폼이 보유한 폼-로컬 스타일시트와
  ///   세대 카운터를 노출해 자식 컨트롤의 Resolve 가 전역 시트 위에 폼 시트를
  ///   캐스케이드(폼 우선)할 수 있게 한다. 폼↔컨트롤 직접 참조를 피해 순환을 방지.
  /// </summary>
  IStyleScope = interface
    ['{3B1C8E5A-6D2F-4A7B-9C0E-5F8A1D2B3C4E}']
    /// <summary>폼-로컬 스타일시트. 미설정이면 nil.</summary>
    function ScopeStyleSheet: TStyleSheet;
    /// <summary>폼 시트 세대 카운터(변경 시 증가) — Resolve 캐시 키에 포함.</summary>
    function ScopeStyleGen: Integer;
  end;

  /// <summary>
  ///   등록된 프리셋 하나의 항목 — 표시용 이름 + 원본 CSS 텍스트.
  ///   CSS 를 등록 시점에 파싱하지 않고 원문 그대로 보관하는 이유는 ApplyPreset 이
  ///   호출될 때(즉 실제로 선택됐을 때)만 FPresetSheet.Parse 를 태우기 위해서다 —
  ///   등록만 해 두고 쓰지 않는 프리셋이 있어도 비용이 없다.
  /// </summary>
  TPresetEntry = record
    /// <summary>사람이 읽는 표시 이름(예: 'Windows 11'). 선택 UI 용.</summary>
    DisplayName: string;
    /// <summary>프리셋의 원본 CSS-like 텍스트. ApplyPreset 이 FPresetSheet.Parse 에 그대로 넘긴다.</summary>
    Css: string;
  end;

  /// <summary>
  ///   CSS-like 스타일 캐스케이드 매니저. 싱글톤.
  ///   TStyleSheet 를 내부에 보유하며 셀렉터 특이도(Specificity) + 소스 순서로
  ///   병합된 TResolvedStyle 을 Resolve 하고 결과를 캐싱한다.
  /// </summary>
  TStyleManager = class
  strict private
    class var FInstance: TStyleManager;
    class destructor Destroy;
  private
    /// <summary>
    ///   내장 기본 시트(Vcl.StyleDefaults.DefaultStyleSheetCss). 생성 시 1회 로드되고
    ///   이후 다시 채워지지 않는다 — FSheet(앱 전역 시트)와 별도 슬롯이라 앱이
    ///   LoadFromText 로 FSheet 를 교체해도(TStyleSheet.Parse 는 FRules.Clear 로
    ///   기존 내용을 지운다) 기본값이 함께 지워지지 않는다.
    /// </summary>
    FBaseSheet: TStyleSheet;
    /// <summary>
    ///   프리셋 시트 — ApplyPreset 이 선택된 프리셋의 CSS 를 Parse 해 채운다.
    ///   Parse 는 FRules.Clear 로 시작하므로 ApplyPreset 을 다시 부르면(다른 프리셋으로
    ///   전환하든 같은 프리셋을 다시 적용하든) 이전 내용이 항상 먼저 지워진다 —
    ///   프리셋은 켜켜이 쌓이는 레이어가 아니라 서로 대체하는 대안이다.
    /// </summary>
    FPresetSheet: TStyleSheet;
    /// <summary>
    ///   유틸리티 클래스 시트(Vcl.StyleUtility.inc, Tailwind 이름: bg-blue-600, rounded-lg ...).
    ///   생성 시 1회 로드. 프리셋 위·앱 전역 시트 아래 — 프리셋이 타입 규칙으로 덮지 못하고,
    ///   앱 시트의 규칙은 여전히 이긴다.
    /// </summary>
    FUtilitySheet: TStyleSheet;
    /// <summary>등록된 프리셋 레지스트리. 키 = 프리셋 이름. 내장·앱 프리셋을 구분하지 않는다.</summary>
    FPresets: TDictionary<string, TPresetEntry>;
    /// <summary>현재 적용된 프리셋 이름(빈 문자열 = 없음). 선택 UI 가 표시에 쓴다.</summary>
    FActivePreset: string;
    FSheet: TStyleSheet;
    FCache: TDictionary<string, TResolvedStyle>;
    /// <summary>
    ///   ResolveCore 가 마지막으로 FCache 를 비웠을 때 관측한 ThemeGeneration.
    ///   FCache 키에 ThemeGeneration 이 들어가 있어 테마를 바꿀 때마다 이전 세대 항목이
    ///   더 이상 조회되지 않는데, LoadFromText/ApplyPreset(FSheetGen 변경) 때만 FCache 를
    ///   비웠으므로 그 이전 세대 항목들이 도달 불가 상태로 계속 쌓였다(다크/라이트 토글이
    ///   잦은 세션에서 단조 증가). ResolveCore 진입 시 이 값과 현재 ThemeGeneration 을
    ///   비교해 다르면 FCache 를 통째로 비우고 갱신한다 — 다음 조회에서 새 세대 키로
    ///   금방 다시 채워지므로 결과가 바뀌지는 않는다(순수 메모리 누수 수정).
    /// </summary>
    FCacheThemeGen: Integer;
    FDesignLoaded: Boolean;
    /// <summary>
    ///   시트 세대 카운터. LoadFromText(앱 전역 시트 FSheet 교체) 뿐 아니라 ApplyPreset
    ///   (프리셋 시트 FPresetSheet 교체)에도 함께 증가한다 — 둘 다 "캐스케이드 구성이
    ///   바뀌었다"는 같은 성격의 사건이라 별도 카운터를 두지 않고 재사용한다.
    ///   컨트롤 측 캐시(TCustomControl.ResolvedStyle)가 이 값을 테마 세대·폼 스코프
    ///   세대와 함께 비교해, 앱이 CSS 를 다시 로드하거나 프리셋을 전환했을 때 캐시가
    ///   옛 결과를 계속 돌려주지 않도록 한다.
    /// </summary>
    FSheetGen: Integer;
    /// <summary>
    ///   셀렉터가 주어진 조상 타입명 배열·클래스 목록·부분 이름에 매칭되는지 판정하고 특이도 점수를 반환.
    ///   ATypeNames 는 깊이 순(인덱스 0 = 실제 클래스, 이후 조상). 셀렉터 타입이 조상 어디에도
    ///   없으면 -1. 부분(APart)이 셀렉터의 PartName 과 정확히 일치하지 않으면 -1 —
    ///   부분 없는 규칙(PartName='')은 부분 조회(APart&lt;&gt;'')에 적용되지 않고, 그 역도 마찬가지다
    ///   (프레임 색이 부분에 새거나 부분 색이 프레임에 새는 것을 막는 격리 게이트).
    ///   점수 = 부분 +1500(클래스보다 강함) + 클래스 +1000 + 타입 +(100 - 매칭 깊이).
    ///   부분은 "어느 요소인가"를 가리켜 타입에 가깝고 클래스보다 우선하도록 둔다.
    ///   상태(State)는 이 점수에 관여하지 않는다 — MergeSheetInto 가 상태 규칙을 별도 단계로
    ///   normal 규칙 위에 무조건 덮어써 상태가 부분/클래스/타입보다 항상 강하다(구조적 보장).
    ///   더 파생된(깊이 작은) 타입이 우선.
    /// </summary>
    function Specificity(const ASel: TSelector; const ATypeNames: TArray<string>; const AClassList: TArray<string>; const APart: string): Integer;
    /// <summary>
    ///   주어진 시트의 매칭 규칙(normal + 상태)을 특이도+Order 순으로 ABase 에 병합한다.
    ///   전역 시트와 폼 스코프 시트 양쪽에서 재사용된다.
    /// </summary>
    procedure MergeSheetInto(var ABase: TResolvedStyle; ASheet: TStyleSheet; const ATypeNames: TArray<string>; const AClassList: TArray<string>; AState: TControlStyleState; const APart: string);
    /// <summary>
    ///   Resolve 의 공통 코어. 조상 타입명 배열을 받아 전역+스코프 시트를 캐스케이드 병합한다.
    ///   캐시 키는 타입명 배열을 '&gt;' 로 조인해 문자열 경로(단일명)와 충돌하지 않게 하고,
    ///   부분 이름(APart)도 별도 구획으로 포함해 부분끼리·부분과 클래스 이름이 겹쳐도 충돌하지 않는다.
    /// </summary>
    function ResolveCore(const ATypeNames: TArray<string>; const AClasses: string; AState: TControlStyleState; AScopeSheet: TStyleSheet; AScopeGen: Integer; const APart: string): TResolvedStyle;
  public
    /// <summary>
    ///   디자인타임 WYSIWYG 용 전역 스타일시트 경로(class var).
    ///   설정되면 EnsureDesignLoaded 가 env/레지스트리보다 우선해 이 경로를 로드한다.
    ///   주로 테스트에서 직접 지정한다.
    /// </summary>
    class var DesignStyleSheetPath: string;
    /// <summary>
    ///   디자인 시점에 적용할 <b>테마 이름</b>(예: 'Windows 11 Dark'). 지정하면
    ///   <see cref="EnsureDesignLoaded"/> 가 env/레지스트리보다 우선해 이 테마를 적용한다.
    /// </summary>
    /// <remarks>
    ///   주의: 폼 디자이너는 앱 프로세스가 아니다 — 앱이 시작할 때 부르는 <c>SetThemeByName</c>/
    ///   <c>ApplyPreset</c> 은 IDE 안에서 실행되지 않는다. 그래서 디자이너에서 실제 모양을 보려면
    ///   IDE 쪽에도 같은 선택을 알려 줘야 한다. 이 값(또는 환경변수 <c>LUMI_DESIGN_THEME</c>,
    ///   레지스트리 <c>HKCU\Software\SuperCom\Vcl.Style\DesignTheme</c>)이 그 통로다.
    ///   테마가 모양 프리셋을 지목하므로(Vcl.Themes 참조) <b>색과 모양이 함께</b> 반영된다.
    /// </remarks>
    class var DesignThemeName: string;
    /// <summary>
    ///   디자인 시점에 적용할 <b>컨트롤 밀도</b> 이름('compact'/'normal'/'relaxed').
    /// </summary>
    /// <remarks>
    ///   주의: 밀도는 <b>배치하는 순간</b>의 크기를 정한다 — 컨트롤이 부모에 붙을 때
    ///   <c>UpdateDensity(True)</c> 가 전역 <c>ControlDensity</c> 를 읽어 높이를 잡고,
    ///   디자이너는 그 높이를 그대로 <c>.dfm</c> 에 저장한다. 그래서 IDE 쪽 전역값을 미리
    ///   맞춰 두면 <b>새로 놓는 컨트롤이 처음부터 그 밀도로</b> 나온다.
    ///
    ///   이미 놓인 컨트롤은 바뀌지 않는다 — <c>.dfm</c> 에 적힌 높이가 우선이다(무회귀 규칙).
    ///   지정 경로는 테마와 같다: 이 값 → <c>LUMI_DESIGN_DENSITY</c> → 레지스트리 <c>DesignDensity</c>.
    /// </remarks>
    class var DesignDensityName: string;
    constructor Create;
    destructor Destroy; override;

    /// <summary>전역 싱글톤 인스턴스(lazy 생성).</summary>
    class function Instance: TStyleManager;
    /// <summary>
    ///   디자인 시점에 전역 스타일시트를 1회 로드한다(이미 로드면 즉시 반환).
    ///   경로 우선순위: DesignStyleSheetPath → 환경변수 LUMI_DESIGN_STYLESHEET →
    ///   레지스트리 HKCU\Software\SuperCom\Vcl.Style\DesignStyleSheet.
    ///   파일이 존재하면 LoadFromFile, 어떤 경우든 로드 시도 플래그를 세워 재시도를 막는다.
    ///   런타임(csDesigning=False)에서는 호출되지 않아 회귀가 없다.
    /// </summary>
    procedure EnsureDesignLoaded;
    /// <summary>
    ///   디자인 로드 상태를 초기화한다(테스트용). 로드 플래그를 내리고 전역 시트를 클리어한다.
    /// </summary>
    procedure ResetDesignLoaded;
    /// <summary>CSS 텍스트 로드(현재 시트 교체 + 캐시 클리어).</summary>
    /// <param name="ACss">파싱할 CSS-like 텍스트.</param>
    procedure LoadFromText(const ACss: string);
    /// <summary>파일에서 CSS 로드. 파일이 없으면 무시.</summary>
    /// <param name="APath">CSS 파일 경로.</param>
    procedure LoadFromFile(const APath: string);
    /// <summary>
    ///   시트 세대 카운터. LoadFromText(앱 전역 시트)와 ApplyPreset(프리셋 시트) 모두
    ///   이 값을 증가시킨다. 컨트롤 측 결과 캐시가 무효화 시점을 판단하는 데 사용한다.
    /// </summary>
    property SheetGeneration: Integer read FSheetGen;
    /// <summary>
    ///   타입명·클래스 목록(공백 구분)·상태로 캐스케이드 병합된 스타일을 반환.
    ///   매칭 규칙이 없으면 EmptyStyle 반환.
    /// </summary>
    /// <param name="ATypeName">컨트롤 타입명(예: 'TButton').</param>
    /// <param name="AClasses">공백으로 구분된 스타일 클래스 목록(예: 'primary large').</param>
    /// <param name="AState">대상 컨트롤 상태.</param>
    /// <param name="AScopeSheet">폼-로컬 스타일시트(폼 우선 캐스케이드). nil 이면 전역만.</param>
    /// <param name="AScopeGen">폼 시트 세대 카운터(캐시 키 분리용).</param>
    /// <param name="APart">부분(part) 이름. '' 이면 컨트롤 프레임 자체(부분 없는 규칙만 매칭).</param>
    /// <returns>캐스케이드 병합된 TResolvedStyle.</returns>
    function Resolve(const ATypeName, AClasses: string; AState: TControlStyleState; AScopeSheet: TStyleSheet = nil; AScopeGen: Integer = 0; const APart: string = ''): TResolvedStyle; overload;
    /// <summary>
    ///   클래스 기반(is-a) 캐스케이드 병합 스타일을 반환. AClass 의 조상 체인 전체를
    ///   타입 셀렉터 매칭에 사용해 부모 타입 셀렉터(예: TButton)가 서브클래스에도 적용된다.
    ///   더 파생된 타입 셀렉터가 더 얕은 조상 셀렉터보다 우선한다.
    /// </summary>
    /// <param name="AClass">대상 컨트롤의 클래스(ClassType).</param>
    /// <param name="AClasses">공백으로 구분된 스타일 클래스 목록(예: 'primary large').</param>
    /// <param name="AState">대상 컨트롤 상태.</param>
    /// <param name="AScopeSheet">폼-로컬 스타일시트(폼 우선 캐스케이드). nil 이면 전역만.</param>
    /// <param name="AScopeGen">폼 시트 세대 카운터(캐시 키 분리용).</param>
    /// <param name="APart">부분(part) 이름. '' 이면 컨트롤 프레임 자체(부분 없는 규칙만 매칭).</param>
    /// <returns>캐스케이드 병합된 TResolvedStyle.</returns>
    function Resolve(AClass: TClass; const AClasses: string; AState: TControlStyleState; AScopeSheet: TStyleSheet = nil; AScopeGen: Integer = 0; const APart: string = ''): TResolvedStyle; overload;

    /// <summary>
    ///   이름 붙은 룩앤필 프리셋을 등록한다. 앱이 자기 프리셋을 추가할 수 있다.
    ///   같은 이름으로 다시 등록하면 기존 항목을 덮어쓴다(재등록 = 갱신).
    /// </summary>
    /// <remarks>
    ///   주의: 내장 프리셋('win11'·'flat')도 이 메서드로 등록된다(Instance 최초 생성 직후) —
    ///   내장이 앱과 다른 특권 경로를 갖지 않는다.
    /// </remarks>
    /// <param name="AName">프리셋 식별자(예: 'win11'). ApplyPreset/PresetNames 가 이 이름을 쓴다.</param>
    /// <param name="ADisplayName">사람이 읽는 표시 이름(선택 UI 용).</param>
    /// <param name="ACss">프리셋의 CSS-like 텍스트. ApplyPreset 이 선택될 때 파싱된다.</param>
    class procedure RegisterPreset(const AName, ADisplayName, ACss: string);
    /// <summary>
    ///   등록된 프리셋을 적용한다. 기본 시트(FBaseSheet) 위, 앱 전역 시트(FSheet) 아래에
    ///   얹힌다. 등록되지 않은 이름이면 경고를 남기고 아무것도 바꾸지 않는다(예외를 던지지
    ///   않는다 — 오타 하나로 앱이 죽지 않도록. Vcl.Style 파서의 다른 "알 수 없는 값" 처리와
    ///   같은 방침).
    /// </summary>
    /// <remarks>
    ///   주의: 이전에 적용한 프리셋은 자동으로 지워진다 — 프리셋은 서로 대체하는 대안이지
    ///   쌓이는 레이어가 아니다(FPresetSheet.Parse 가 내부적으로 FRules.Clear 부터 한다).
    ///   두 프리셋이 절반씩 섞인 상태는 추적할 수 없으므로 만들지 않는다.
    /// </remarks>
    /// <param name="AName">RegisterPreset 에 등록한 프리셋 식별자.</param>
    class procedure ApplyPreset(const AName: string);
    /// <summary>등록된 프리셋 이름 목록(앱이 선택 UI 를 만들 수 있게). 등록 순서는 보장하지 않는다.</summary>
    /// <returns>등록된 프리셋 이름 배열.</returns>
    class function  PresetNames: TArray<string>;
    /// <summary>
    ///   프리셋의 표시 이름. 등록되지 않은 이름이면 이름 자체를 돌려준다.
    /// </summary>
    /// <param name="AName">프리셋 식별자.</param>
    /// <returns>사람이 읽는 표시 이름.</returns>
    class function  PresetDisplayName(const AName: string): string;
    /// <summary>
    ///   현재 적용된 프리셋 이름. 적용된 것이 없으면 빈 문자열.
    /// </summary>
    class function  ActivePreset: string;
    /// <summary>
    ///   적용 중인 프리셋을 해제한다(내장 기본 시트만 남는다).
    /// </summary>
    class procedure ClearPreset;
  end;

/// <summary>
///   주어진 컨트롤의 부모 폼이 IStyleScope 를 구현하면 그 스코프를 반환한다.
///   가장 가까운 플랫폼 폼(Vcl.Base.Forms.TForm)을 찾고 Supports 로 질의. 실패 시 nil.
/// </summary>
/// <param name="AControl">스코프를 조회할 컨트롤.</param>
/// <returns>부모 폼의 IStyleScope. 없으면 nil.</returns>
function OwningStyleForm(AControl: TControl): IStyleScope;

/// <summary>모든 필드가 미설정인 빈 스타일을 반환한다.</summary>
function EmptyStyle: TResolvedStyle;

var
  /// <summary>애플리케이션 시트의 :root 글꼴. 컨트롤이 글꼴을 직접 정하지 않았을 때 쓴다. '' / -1 = 없음.</summary>
  SheetRootFontName: string;
  SheetRootFontSize: Integer = -1;

/// <summary>:root 의 font-family(목록 가능)와 font-size(px, pt)를 SheetRootFontName/Size 로 바꾼다.</summary>
procedure SetRootFont(const AFamily, ASize: string);

const
  /// <summary>컨트롤 규칙에 쓸 수 있는 속성(<c>ParseDeclarations</c> 가 읽는 것). 빌드가 다른 이름을 LUMI2002 로 알린다.</summary>
  /// <remarks>height 와 width 는 적을 수 있으나 듣지 않는다 — 실행할 때 로그로 알린다.</remarks>
  StylePropertyNames: array[0..26] of string = ('background', 'background-color', 'bg', 'color', 'fg', 'border-color', 'border-width',
    'border-radius', 'font-family', 'font-size', 'font-weight', 'text-decoration', 'font-style', 'padding', 'padding-left',
    'padding-top', 'padding-right', 'padding-bottom', 'border', 'border-style', 'opacity', 'text-align', 'caret-color', 'cursor',
    'transition', 'height', 'width');

/// <summary>컨트롤 규칙이 그 값을 읽는지. 빌드가 읽지 못하는 값을 LUMI2003 으로 알린다.</summary>
function StyleValueReads(const AName, AValue: string): Boolean;

/// <summary>
///   유틸리티 클래스 시트의 CSS 텍스트(Tailwind 이름·팔레트, SC 가 그리는 속성만).
///   모든 앱에 들어 있다 — StyleClass := 'bg-blue-600 text-white rounded-lg'.
///   IDE 의 StyleClass 목록이 여기서 클래스 이름을 읽는다.
/// </summary>
function UtilityStyleSheetCss: string;

/// <summary>
///   범위 시트의 새 세대 번호(프로세스 안에서 유일). IStyleScope 를 구현하는 쪽이 시트를
///   바꿀 때마다 받는다 — Resolve 캐시 키가 세대로 범위를 가르므로 범위끼리 겹치면 안 된다.
/// </summary>
function NextScopeStyleGen: Integer;

/// <summary>스타일 색이 설정됐으면 그것을, 아니면 기본(Theme)색을 반환.</summary>
/// <param name="AStyle">스타일에서 읽은 색. clNone·clDefault 이면 미설정.</param>
/// <param name="ADefault">스타일 미설정 시 사용할 기본색(보통 Theme 토큰 값).</param>
/// <returns>AStyle 이 clNone·clDefault 가 아니면 AStyle, 그렇지 않으면 ADefault.</returns>
function PickColor(AStyle, ADefault: TColor): TColor;

/// <summary>스타일 정수가 설정(>=0)됐으면 그것을, 아니면 기본을 반환.</summary>
/// <param name="AStyle">스타일에서 읽은 정수. 음수이면 미설정.</param>
/// <param name="ADefault">스타일 미설정 시 사용할 기본 정수.</param>
/// <returns>AStyle >= 0 이면 AStyle, 그렇지 않으면 ADefault.</returns>
function PickInt(AStyle, ADefault: Integer): Integer;

/// <summary>스타일 실수가 설정(>=0)됐으면 그것을, 아니면 기본을 반환.</summary>
/// <param name="AStyle">스타일에서 읽은 실수. 음수이면 미설정.</param>
/// <param name="ADefault">스타일 미설정 시 사용할 기본 실수.</param>
/// <returns>AStyle >= 0 이면 AStyle, 그렇지 않으면 ADefault.</returns>
function PickFloat(AStyle, ADefault: Single): Single;

/// <summary>스타일 문자열이 '' 가 아니면 그 값, 아니면 ADefault.</summary>
/// <param name="AStyle">스타일에서 읽은 문자열. '' 이면 미설정.</param>
/// <param name="ADefault">스타일 미설정 시 사용할 기본 문자열.</param>
/// <returns>AStyle 이 '' 가 아니면 AStyle, 그렇지 않으면 ADefault.</returns>
function PickStr(const AStyle, ADefault: string): string;

/// <summary>
///   색 속성 해석 + 투명 처리. AStyle 이 STYLE_TRANSPARENT 면 False(그리지 말 것),
///   아니면 PickColor 결과를 AOut 에 담고 True.
/// </summary>
/// <param name="AStyle">스타일에서 읽은 색. STYLE_TRANSPARENT 면 투명, clNone 이면 미설정.</param>
/// <param name="ADefault">스타일 미설정 시 사용할 기본색(보통 Theme 토큰 값).</param>
/// <param name="AOut">해석된 색. 투명이면 clNone.</param>
/// <returns>그려야 하면 True, 투명이면 False.</returns>
function ResolveStyleColor(AStyle, ADefault: TColor; out AOut: TColor): Boolean;

/// <summary>
///   CSS 색 값 문자열을 TColor 로 해석한다.
///   지원 형식:
///   - #RRGGBB (16진수, 대소문자 무관)
///   - transparent (clNone 반환)
///   - var(--토큰명) (Theme 조회)
///   - 토큰명 (영문/숫자/.-_ 만 허용, Theme 조회)
/// </summary>
/// <param name="AValue">파싱할 색 값 문자열.</param>
/// <param name="AColor">파싱 성공 시 결과 TColor. 실패 시 미정의.</param>
/// <returns>파싱에 성공하면 True, 실패하면 False.</returns>
function ParseColorValue(const AValue: string; out AColor: TColor): Boolean;

/// <summary>
///   AOver 의 설정된 필드만 ABase 에 병합(캐스케이드).
///   '설정됨' 판정: 색 &lt;&gt; clNone, 숫자 &gt;= 0, 문자열 &lt;&gt; '', FontStyleSet = True.
/// </summary>
/// <param name="ABase">기반 스타일(병합 대상). 인라인 수정됨.</param>
/// <param name="AOver">덮어쓸 스타일.</param>
procedure MergeStyle(var ABase: TResolvedStyle; const AOver: TResolvedStyle);

resourcestring
  SStylePartAlphaUnsupportedFormat = 'Vcl.Style: 부분 알파 미지원, 불투명 처리 "%s"';
  SStyleUnknownBackgroundFormat = 'Vcl.Style: 알 수 없는 background 값 "%s"';
  SStyleUnknownColorFormat = 'Vcl.Style: 알 수 없는 color 값 "%s"';
  SStyleUnknownBorderColorFormat = 'Vcl.Style: 알 수 없는 border-color 값 "%s"';
  SStyleUnknownBorderWidthFormat = 'Vcl.Style: 알 수 없는 border-width 값 "%s"';
  SStyleUnknownBorderRadiusFormat = 'Vcl.Style: 알 수 없는 border-radius 값 "%s"';
  SStyleUnknownFontSizeFormat = 'Vcl.Style: 알 수 없는 font-size 값 "%s"';
  SStyleUnsupportedFontWeightFormat = 'Vcl.Style: 미지원 font-weight 값 "%s"';
  SStyleUnsupportedFontStyleFormat = 'Vcl.Style: 미지원 font-style 값 "%s"';
  SStylePaddingNotRenderedYet = 'Vcl.Style: padding 속성은 1차 범위에서 렌더에 미적용입니다(파싱만).';
  SStyleUnknownPaddingFormat = 'Vcl.Style: 알 수 없는 padding 값 "%s"';
  SStyleUnknownPaddingLeftFormat = 'Vcl.Style: 알 수 없는 padding-left 값 "%s"';
  SStyleUnknownPaddingTopFormat = 'Vcl.Style: 알 수 없는 padding-top 값 "%s"';
  SStyleUnknownPaddingRightFormat = 'Vcl.Style: 알 수 없는 padding-right 값 "%s"';
  SStyleUnknownPaddingBottomFormat = 'Vcl.Style: 알 수 없는 padding-bottom 값 "%s"';
  SStyleUnknownPropertyFormat = 'Vcl.Style: 알 수 없는 속성 "%s"';
  SStyleUnknownBorderFormat = 'Vcl.Style: 알 수 없는 border 값 "%s"';
  SStyleUnknownOpacityFormat = 'Vcl.Style: 알 수 없는 opacity 값 "%s"';
  SStyleUnknownTextAlignFormat = 'Vcl.Style: 알 수 없는 text-align 값 "%s"';
  SStyleSizeNotForControlsFormat = 'Vcl.Style: 컨트롤의 %s 는 스타일이 아니라 속성(Width, Height)으로 정합니다.';
  SStyleCompoundSelectorUnsupportedFormat = 'Vcl.Style: 복합 셀렉터 미지원, skip: "%s"';
  SStyleCombinatorSelectorUnsupportedFormat = 'Vcl.Style: 결합자 셀렉터 미지원, skip: "%s"';
  SStyleEmptyPartNameFormat = 'Vcl.Style: 빈 부분 이름 "::", skip: "%s"';
  SStyleDuplicatePartSeparatorFormat = 'Vcl.Style: 부분(part) 구분자 "::" 가 두 번 이상 사용됨, skip: "%s"';
  SStyleInvalidPartNameFormat = 'Vcl.Style: 잘못된 부분 이름 "%s", skip';
  SStyleUnknownStateFormat = 'Vcl.Style: 알 수 없는 상태 ":%s", skip';
  SStyleInvalidTypeNameFormat = 'Vcl.Style: 잘못된 타입명 "%s", skip';
  SStyleInvalidClassNameFormat = 'Vcl.Style: 잘못된 클래스명 "%s", skip';
  SStyleUnregisteredPresetFormat = 'Vcl.Style: 등록되지 않은 프리셋 "%s", 무시';

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  System.Generics.Defaults,
  System.Win.Registry,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.Base.Forms,
  System.Log,
  Vcl.StyleDefaults,
  Vcl.Themes,
  System.Lang;
{$ENDREGION}

{ UtilitySheet: generated (source/vcl/tools/gen-utility-css.py) }
{$I Vcl.StyleUtility.inc}

function UtilityStyleSheetCss: string;
begin
  Result := UtilitySheet;
end;

var
  GScopeStyleGenSeq: Integer = 0;

function NextScopeStyleGen: Integer;
begin
  Inc(GScopeStyleGenSeq);
  Result := GScopeStyleGenSeq;
end;

// ---------------------------------------------------------------------------
// 내부 헬퍼
// ---------------------------------------------------------------------------

type
  // CSS 명명색 항목. Value 는 TColor(0x00BBGGRR) 표기.
  TNamedColor = record
    Name: string;
    Value: TColor;
  end;

const
  // CSS 명명색 실용 세트. 주의: TColor 는 0x00BBGGRR — 아래 값은 BGR 표기.
  CNamedColors: array[0..16] of TNamedColor = (
    (Name: 'black';   Value: $000000),
    (Name: 'white';   Value: $FFFFFF),
    (Name: 'red';     Value: $0000FF),
    (Name: 'green';   Value: $008000),
    (Name: 'blue';    Value: $FF0000),
    (Name: 'navy';    Value: $800000),
    (Name: 'gray';    Value: $808080),
    (Name: 'silver';  Value: $C0C0C0),
    (Name: 'maroon';  Value: $000080),
    (Name: 'olive';   Value: $008080),
    (Name: 'lime';    Value: $00FF00),
    (Name: 'teal';    Value: $808000),
    (Name: 'aqua';    Value: $FFFF00),
    (Name: 'fuchsia'; Value: $FF00FF),
    (Name: 'purple';  Value: $800080),
    (Name: 'orange';  Value: $00A5FF),
    (Name: 'yellow';  Value: $00FFFF)
  );

// 명명색 테이블에서 이름을 찾는다(대소문자 무관). 찾으면 True + 색.
function TryParseNamedColor(const AName: string; out AColor: TColor): Boolean;
begin
  for var I := Low(CNamedColors) to High(CNamedColors) do
  begin
    if SameText(CNamedColors[I].Name, AName) then
    begin
      AColor := CNamedColors[I].Value;
      Exit(True);
    end;
  end;

  Result := False;
end;

// 0~255 범위 정수로 변환. 실패하거나 범위 밖이면 False.
function TryParseByteChannel(const AValue: string; out AByte: Integer): Boolean;
begin
  if not TryStrToInt(Trim(AValue), AByte) then
  begin
    Exit(False);
  end;

  Result := (AByte >= 0) and (AByte <= 255);
end;

// rgb(r,g,b) / rgba(r,g,b,a) 형식을 파싱한다. AHasAlpha=True 면 알파 4번째 인자 필수.
// a==0 → STYLE_TRANSPARENT, a∈(0,1) → 색 + Warn(부분 알파 미지원), a==1 → 색.
function TryParseRgbFunc(const AValue: string; AHasAlpha: Boolean; out AColor: TColor): Boolean;
begin
  Result := False;

  var LOpen := AValue.IndexOf('(');

  if LOpen < 0 then
  begin
    Exit;
  end;

  if not AValue.EndsWith(')') then
  begin
    Exit;
  end;

  // 괄호 안쪽 인자 추출
  var LInner := Copy(AValue, LOpen + 2, Length(AValue) - LOpen - 2);
  var LArgs := LInner.Split([',']);

  if AHasAlpha then
  begin
    if Length(LArgs) <> 4 then
    begin
      Exit;
    end;
  end
  else
  begin
    if Length(LArgs) <> 3 then
    begin
      Exit;
    end;
  end;

  var LR: Integer;
  var LG: Integer;
  var LB: Integer;

  if not TryParseByteChannel(LArgs[0], LR) then
  begin
    Exit;
  end;

  if not TryParseByteChannel(LArgs[1], LG) then
  begin
    Exit;
  end;

  if not TryParseByteChannel(LArgs[2], LB) then
  begin
    Exit;
  end;

  if AHasAlpha then
  begin
    var LAlpha: Double;

    // 로케일 독립 파싱 — 콤마 소수점 로케일에서도 '0.5' 정상 변환
    if not TryStrToFloat(Trim(LArgs[3]), LAlpha, TFormatSettings.Invariant) then
    begin
      Exit;
    end;

    if (LAlpha < 0) or (LAlpha > 1) then
    begin
      Exit;
    end;

    if LAlpha = 0 then
    begin
      // 완전 투명 → 명시적 투명 센티넬
      AColor := STYLE_TRANSPARENT;
      Exit(True);
    end;

    if LAlpha < 1 then
    begin
      // 부분 알파 미지원 — 색은 사용하되 경고
      TLog.Instance.Warn(
        SRes(@SStylePartAlphaUnsupportedFormat, [AValue]), 'Vcl.Style');
    end;
  end;

  AColor := TColor(RGB(Byte(LR), Byte(LG), Byte(LB)));
  Result := True;
end;

// 문자열이 토큰명으로 유효한지 검사: 영문/숫자/점/하이픈/밑줄만 허용
function IsValidTokenName(const AName: string): Boolean;
begin
  if AName = '' then
  begin
    Exit(False);
  end;

  for var LCh in AName do
  begin
    if not CharInSet(LCh, ['a'..'z', 'A'..'Z', '0'..'9', '.', '-', '_']) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

// 값 문자열이 'token(이름)' 꼴인지 검사한다. 공백을 허용한다('token( bg.input )'도 인식).
// 파싱 시점에는 이름을 색으로 풀지 않는다 — 해석(Resolve) 시점까지 문자열 그대로 보관해야
// 팔레트가 바뀌어도(다크/라이트 전환) 시트를 다시 만들 필요가 없다.
function TryParseTokenValue(const AValue: string; out AToken: string): Boolean;
begin
  Result := False;
  var LTrimmed := Trim(AValue);

  if not SameText(Copy(LTrimmed, 1, 6), 'token(') then
  begin
    Exit;
  end;

  if LTrimmed[Length(LTrimmed)] <> ')' then
  begin
    Exit;
  end;

  var LInner := Trim(Copy(LTrimmed, 7, Length(LTrimmed) - 7));

  if not IsValidTokenName(LInner) then
  begin
    Exit;
  end;

  AToken := LInner;
  Result := True;
end;

// 'px' 접미어가 있으면 제거한 뒤 정수 변환. 실패 시 False.
function TryParsePxInt(const AValue: string; out AInt: Integer): Boolean;
begin
  var LVal := Trim(AValue);

  if LVal.EndsWith('px', True) then
  begin
    LVal := Trim(Copy(LVal, 1, Length(LVal) - 2));
  end;

  Result := TryStrToInt(LVal, AInt);
end;

// font-size: CSS 의 px(접미어 없으면 px), 또는 pt. 컨트롤의 Font.Size 는 pt 라서 px 는 72/96 으로 환산한다
// (Vcl.Styles 의 px 와 같은 글자 크기: 12px = 9pt). 실패 시 False.
function TryParseFontSizePt(const AValue: string; out APoints: Integer): Boolean;
begin
  var LVal := Trim(AValue);
  var LIsPoint := LVal.EndsWith('pt', True);
  if LIsPoint or LVal.EndsWith('px', True) then
    LVal := Trim(Copy(LVal, 1, Length(LVal) - 2));
  var LNumber: Double;
  Result := TryStrToFloat(LVal, LNumber, TFormatSettings.Invariant) and (LNumber > 0);
  if Result then
  begin
    if not LIsPoint then
      LNumber := LNumber * 72 / 96;
    APoints := Round(LNumber);
    if APoints < 1 then
      APoints := 1;
  end;
end;

// 'px' 접미어가 있으면 제거한 뒤 실수 변환. 실패 시 False.
function TryParsePxFloat(const AValue: string; out AFloat: Single): Boolean;
begin
  var LVal := Trim(AValue);

  if LVal.EndsWith('px', True) then
  begin
    LVal := Trim(Copy(LVal, 1, Length(LVal) - 2));
  end;

  var LDouble: Double;
  // 로케일 독립 파싱 — 콤마 소수점 로케일에서도 '1.5' 가 정상 변환되도록
  Result := TryStrToFloat(LVal, LDouble, TFormatSettings.Invariant);

  if Result then
  begin
    AFloat := LDouble;
  end;
end;

// /* */ 블록 주석 제거
function RemoveCssComments(const ACss: string): string;
begin
  var LBuilder := TStringBuilder.Create;
  try
    var LI := 1;
    var LLen := Length(ACss);

    while LI <= LLen do
    begin
      // /* 시작 탐지
      if (LI < LLen) and (ACss[LI] = '/') and (ACss[LI + 1] = '*') then
      begin
        Inc(LI, 2);

        // */ 닫는 부분 탐색
        while LI <= LLen do
        begin
          if (LI < LLen) and (ACss[LI] = '*') and (ACss[LI + 1] = '/') then
          begin
            Inc(LI, 2);
            Break;
          end;

          Inc(LI);
        end;
      end
      else
      begin
        LBuilder.Append(ACss[LI]);
        Inc(LI);
      end;
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

// ---------------------------------------------------------------------------
// EmptyStyle
// ---------------------------------------------------------------------------

function EmptyStyle: TResolvedStyle;
begin
  Result.Bg := clNone;
  Result.BgToken := '';
  Result.Fg := clNone;
  Result.FgToken := '';
  Result.BorderColor := clNone;
  Result.BorderColorToken := '';
  Result.BorderWidth := -1;
  Result.Radius := -1;
  Result.FontName := '';
  Result.FontSize := -1;
  Result.FontStyle := [];
  Result.FontStyleSet := False;
  Result.PadLeft := -1;
  Result.PadTop := -1;
  Result.PadRight := -1;
  Result.PadBottom := -1;
  Result.TextAlign := -1;
  Result.Opacity := -1;
  Result.CaretColor := clNone;
  Result.CursorName := '';
  Result.BgOverChosen := False;
  Result.FgOverChosen := False;
  Result.BgAuthored := False;
  Result.FgAuthored := False;
end;

// ---------------------------------------------------------------------------
// PickColor / PickInt / PickFloat
// ---------------------------------------------------------------------------

function PickColor(AStyle, ADefault: TColor): TColor;
begin
  { 주의: clDefault 도 미설정이다 — 컨트롤 속성의 기본값(예: TShape.FillColor = clDefault,
    「테마 색」)이 그대로 넘어온다. 실제 색으로 쓰면 검정으로 칠해진다. }
  if (AStyle <> clNone) and (AStyle <> clDefault) then
  begin
    Result := AStyle;
  end
  else
  begin
    Result := ADefault;
  end;
end;

function PickInt(AStyle, ADefault: Integer): Integer;
begin
  if AStyle >= 0 then
  begin
    Result := AStyle;
  end
  else
  begin
    Result := ADefault;
  end;
end;

function PickFloat(AStyle, ADefault: Single): Single;
begin
  if AStyle >= 0 then
  begin
    Result := AStyle;
  end
  else
  begin
    Result := ADefault;
  end;
end;

function PickStr(const AStyle, ADefault: string): string;
begin
  if AStyle <> '' then
  begin
    Result := AStyle;
    Exit;
  end;

  Result := ADefault;
end;

function ResolveStyleColor(AStyle, ADefault: TColor; out AOut: TColor): Boolean;
begin
  { 먼저 스타일/기본값을 해석한 뒤, 해석 결과가 투명 센티넬이면 '그리지 않음'(False).
    이렇게 해야: ADefault 로 STYLE_TRANSPARENT 를 넘긴 호출부에서도 미설정(clNone)이
    센티넬로 해석돼 False 가 되어, 호출부의 else(원본 Theme 폴백) 가지로 정상 분기한다.
    (과거엔 AStyle 만 검사해 미설정+투명-default 가 True+센티넬색으로 칠해져 검정이 됐다.) }
  AOut := PickColor(AStyle, ADefault);

  if AOut = STYLE_TRANSPARENT then
  begin
    AOut := clNone;
    Result := False;
    Exit;
  end;

  Result := True;
end;

// ---------------------------------------------------------------------------
// ParseColorValue
// ---------------------------------------------------------------------------

function ParseColorValue(const AValue: string; out AColor: TColor): Boolean;
begin
  var LTrimmed := Trim(AValue);

  if LTrimmed = '' then
  begin
    Exit(False);
  end;

  // transparent → 명시적 투명 센티넬(미설정 clNone 과 구분)
  if SameText(LTrimmed, 'transparent') then
  begin
    AColor := STYLE_TRANSPARENT;
    Exit(True);
  end;

  // #RRGGBB 16진수 색
  if (Length(LTrimmed) > 0) and (LTrimmed[1] = '#') then
  begin
    var LHex := Copy(LTrimmed, 2, MaxInt);

    if Length(LHex) <> 6 then
    begin
      Exit(False);
    end;

    var LCode: Integer;
    var LRVal: Integer;
    Val('$' + Copy(LHex, 1, 2), LRVal, LCode);

    if LCode <> 0 then
    begin
      Exit(False);
    end;

    var LGVal: Integer;
    Val('$' + Copy(LHex, 3, 2), LGVal, LCode);

    if LCode <> 0 then
    begin
      Exit(False);
    end;

    var LBVal: Integer;
    Val('$' + Copy(LHex, 5, 2), LBVal, LCode);

    if LCode <> 0 then
    begin
      Exit(False);
    end;

    var LR := Byte(LRVal);
    var LG := Byte(LGVal);
    var LB := Byte(LBVal);
    AColor := TColor(RGB(LR, LG, LB));
    Exit(True);
  end;

  // var(--토큰명) 형식
  if SameText(Copy(LTrimmed, 1, 4), 'var(') and (LTrimmed[Length(LTrimmed)] = ')') then
  begin
    var LInner := Trim(Copy(LTrimmed, 5, Length(LTrimmed) - 5));
    var LToken: string;

    // 선행 '--' 제거
    if Copy(LInner, 1, 2) = '--' then
    begin
      LToken := Copy(LInner, 3, MaxInt);
    end
    else
    begin
      LToken := LInner;
    end;

    // 직접 토큰명 경로와 동일하게 유효성 검사
    if not IsValidTokenName(LToken) then
    begin
      Exit(False);
    end;

    AColor := Theme(LToken);
    Exit(True);
  end;

  // rgba(r,g,b,a) 형식 — rgb 보다 먼저 검사(prefix 'rgba')
  if SameText(Copy(LTrimmed, 1, 5), 'rgba(') then
  begin
    Exit(TryParseRgbFunc(LTrimmed, True, AColor));
  end;

  // rgb(r,g,b) 형식
  if SameText(Copy(LTrimmed, 1, 4), 'rgb(') then
  begin
    Exit(TryParseRgbFunc(LTrimmed, False, AColor));
  end;

  // 명명색 — Theme 토큰 폴백 전에 검사
  if TryParseNamedColor(LTrimmed, AColor) then
  begin
    Exit(True);
  end;

  // 토큰명 — 유효 문자만 허용
  if not IsValidTokenName(LTrimmed) then
  begin
    Exit(False);
  end;

  AColor := Theme(LTrimmed);
  Result := True;
end;

// ---------------------------------------------------------------------------
// MergeStyle
// ---------------------------------------------------------------------------

procedure MergeStyle(var ABase: TResolvedStyle; const AOver: TResolvedStyle);
begin
  { 색 4필드는 리터럴 색과 token() 참조가 서로 배타적이다. 나중에 지정된 쪽이
    이겨야 하므로, 한쪽을 채우면 같은 필드의 반대쪽은 지운다(색↔토큰 양방향). }
  if AOver.Bg <> clNone then
  begin
    ABase.Bg := AOver.Bg;
    ABase.BgToken := '';
  end
  else
  if AOver.BgToken <> '' then
  begin
    ABase.BgToken := AOver.BgToken;
    ABase.Bg := clNone;
  end;

  if AOver.Fg <> clNone then
  begin
    ABase.Fg := AOver.Fg;
    ABase.FgToken := '';
  end
  else
  if AOver.FgToken <> '' then
  begin
    ABase.FgToken := AOver.FgToken;
    ABase.Fg := clNone;
  end;

  if AOver.BorderColor <> clNone then
  begin
    ABase.BorderColor := AOver.BorderColor;
    ABase.BorderColorToken := '';
  end
  else
  if AOver.BorderColorToken <> '' then
  begin
    ABase.BorderColorToken := AOver.BorderColorToken;
    ABase.BorderColor := clNone;
  end;

  if AOver.BorderWidth >= 0 then
  begin
    ABase.BorderWidth := AOver.BorderWidth;
  end;

  if AOver.Radius >= 0 then
  begin
    ABase.Radius := AOver.Radius;
  end;

  if AOver.FontName <> '' then
  begin
    ABase.FontName := AOver.FontName;
  end;

  if AOver.FontSize >= 0 then
  begin
    ABase.FontSize := AOver.FontSize;
  end;

  if AOver.FontStyleSet then
  begin
    ABase.FontStyle := AOver.FontStyle;
    ABase.FontStyleSet := True;
  end;

  if AOver.PadLeft >= 0 then
  begin
    ABase.PadLeft := AOver.PadLeft;
  end;

  if AOver.PadTop >= 0 then
  begin
    ABase.PadTop := AOver.PadTop;
  end;

  if AOver.PadRight >= 0 then
  begin
    ABase.PadRight := AOver.PadRight;
  end;

  if AOver.PadBottom >= 0 then
  begin
    ABase.PadBottom := AOver.PadBottom;
  end;

  if AOver.TextAlign >= 0 then
  begin
    ABase.TextAlign := AOver.TextAlign;
  end;

  if AOver.Opacity >= 0 then
  begin
    ABase.Opacity := AOver.Opacity;
  end;

  if AOver.CaretColor <> clNone then
  begin
    ABase.CaretColor := AOver.CaretColor;
  end;

  if AOver.CursorName <> '' then
  begin
    ABase.CursorName := AOver.CursorName;
  end;
end;

// ---------------------------------------------------------------------------
// OwningStyleForm
// ---------------------------------------------------------------------------

function OwningStyleForm(AControl: TControl): IStyleScope;
begin
  Result := nil;

  if AControl = nil then
  begin
    Exit;
  end;

  { 가장 가까운 플랫폼 폼 — SC 폼(TCustomForm)이든, IDE 디자이너의 표면처럼 VCL 모양이 아닌
    플랫폼 폼이든(GetParentForm 은 후자에서 nil 을 준다) 범위를 가질 수 있다 }
  { 주의: 해제 중인 컨트롤·폼에서는 찾지 않는다 — 종료 때 폼이 사라지는 중에 그 폼에 인터페이스
    참조를 붙였다 떼면(_AddRef/_Release) 해제된 메모리를 읽는다(종료 코드 217) }
  var LControl := AControl;

  while (LControl <> nil) and not (csDestroying in LControl.ComponentState) and not (LControl is Vcl.Base.Forms.TForm) do
  begin
    LControl := LControl.Parent;
  end;

  if (LControl = nil) or (csDestroying in LControl.ComponentState) or not Supports(LControl, IStyleScope, Result) then
  begin
    Result := nil;
  end;
end;

// ---------------------------------------------------------------------------
// TStyleSheet
// ---------------------------------------------------------------------------

{$REGION 'TStyleSheet'}

constructor TStyleSheet.Create;
begin
  inherited Create;
  FRules := TList<TStyleRule>.Create;
end;

destructor TStyleSheet.Destroy;
begin
  FRules.Free;
  inherited Destroy;
end;

// 공백으로 나누되 괄호 안(rgb(0 0 0 / 5%) 같은 값)은 가르지 않는다.
function SplitCssWords(const AValue: string): TArray<string>;
begin
  Result := nil;
  var LDepth := 0;
  var LStart := 1;
  for var I := 1 to Length(AValue) + 1 do
  begin
    var LEnd := I > Length(AValue);
    if not LEnd then
    begin
      if AValue[I] = '(' then
        Inc(LDepth)
      else if AValue[I] = ')' then
        Dec(LDepth);
    end;
    if LEnd or ((AValue[I] = ' ') and (LDepth = 0)) then
    begin
      var LWord := Trim(Copy(AValue, LStart, I - LStart));
      if LWord <> '' then
        Result := Result + [LWord];
      LStart := I + 1;
    end;
  end;
end;

// font-family 목록("Segoe UI", sans-serif)의 첫 글꼴 이름. 따옴표를 벗기고, 일반 이름(sans-serif 등)은
// 대표 글꼴로 옮긴다. 목록 전체가 일반 이름이면 그 대표 글꼴.
function FirstFontFamily(const AValue: string): string;
begin
  Result := '';
  var LFallback := '';
  var LQuoted := False;
  var LStart := 1;
  for var I := 1 to Length(AValue) + 1 do
  begin
    var LEnd := I > Length(AValue);
    if (not LEnd) and (AValue[I] = '"') then
      LQuoted := not LQuoted;
    if LEnd or ((AValue[I] = ',') and not LQuoted) then
    begin
      var LName := Trim(Copy(AValue, LStart, I - LStart));
      LStart := I + 1;
      if (Length(LName) >= 2) and ((LName[1] = '"') or (LName[1] = Chr(39))) and (LName[Length(LName)] = LName[1]) then
        LName := Copy(LName, 2, Length(LName) - 2);
      if LName = '' then
        Continue;
      var LGeneric := '';
      if SameText(LName, 'sans-serif') or SameText(LName, 'system-ui') or SameText(LName, 'ui-sans-serif') then
        LGeneric := 'Segoe UI'
      else if SameText(LName, 'serif') then
        LGeneric := 'Times New Roman'
      else if SameText(LName, 'monospace') or SameText(LName, 'ui-monospace') then
        LGeneric := 'Consolas'
      else if SameText(LName, 'cursive') or SameText(LName, 'fantasy') then
        LGeneric := 'Segoe UI';
      if LGeneric = '' then
      begin
        Result := LName;
        Exit;
      end;
      if LFallback = '' then
        LFallback := LGeneric;
    end;
  end;
  Result := LFallback;
end;

procedure SetRootFont(const AFamily, ASize: string);
begin
  SheetRootFontName := '';
  SheetRootFontSize := -1;
  if AFamily <> '' then
    SheetRootFontName := FirstFontFamily(AFamily);
  var LPoints: Integer;
  if (ASize <> '') and TryParseFontSizePt(ASize, LPoints) then
    SheetRootFontSize := LPoints;
end;

// 선언 블록 문자열을 파싱해 AStyle 에 반영한다.
// 속성을 알 수 없거나 값 변환에 실패하면 Warn 후 skip.
{ AUnread: 읽지 못한 값이 있었는지만 알린다(빌드의 검사 — 로그를 남기지 않는다) }
procedure ParseDeclarations(const ADecl: string; var AStyle: TResolvedStyle; AUnread: PBoolean = nil);

  procedure Unread(const AMessage: string);
  begin
    if AUnread <> nil then
    begin
      AUnread^ := True;
    end
    else
    begin
      TLog.Instance.Warn(AMessage, 'Vcl.Style');
    end;
  end;

begin
  var LParts := ADecl.Split([';']);

  for var LPart in LParts do
  begin
    var LTrimPart := Trim(LPart);

    if LTrimPart = '' then
    begin
      Continue;
    end;

    // 첫 번째 ':' 기준으로 속성명/값 분리
    var LColonPos := LTrimPart.IndexOf(':');

    if LColonPos <= 0 then
    begin
      Continue;
    end;

    var LProp := Trim(Copy(LTrimPart, 1, LColonPos));
    var LVal  := Trim(Copy(LTrimPart, LColonPos + 2, MaxInt));

    if (LProp = '') or (LVal = '') then
    begin
      Continue;
    end;

    // 속성명 → 필드 매핑
    // 주의: 'bg'/'fg' 는 'background'/'color' 의 별칭이다 — Vcl.StyleDefaults.pas(내장 기본
    // 시트·프리셋)가 처음부터 이 축약형을 써 왔는데(예: 'bg: token(bg);') 여기 별칭이
    // 빠져 있었다. 별칭 없이는 SameText 매칭이 전부 실패해 "알 수 없는 속성" 경고만
    // 남기고 규칙이 통째로 무시된다 — Bg/Fg 필드가 항상 미설정(clNone)으로 남아
    // ResolvedStyle 을 실제로 소비하는 컨트롤(Task 5부터)에서 배경·글자색이 전부
    // Theme() 폴백값으로만 그려지는 조용한 회귀가 난다.
    if SameText(LProp, 'background') or SameText(LProp, 'background-color') or SameText(LProp, 'bg') then
    begin
      var LToken: string;

      if TryParseTokenValue(LVal, LToken) then
      begin
        // token(...) 은 색으로 바로 풀지 않는다 — 이름만 보관, 해석 시점에 Theme() 로 푼다.
        AStyle.BgToken := LToken;
        AStyle.Bg := clNone;
      end
      else
      begin
        var LColor: TColor;

        if ParseColorValue(LVal, LColor) then
        begin
          AStyle.Bg := LColor;
          AStyle.BgToken := '';
        end
        else
        begin
          Unread(SRes(@SStyleUnknownBackgroundFormat, [LVal]));
        end;
      end;
    end
    else
    if SameText(LProp, 'color') or SameText(LProp, 'fg') then
    begin
      var LToken: string;

      if TryParseTokenValue(LVal, LToken) then
      begin
        AStyle.FgToken := LToken;
        AStyle.Fg := clNone;
      end
      else
      begin
        var LColor: TColor;

        if ParseColorValue(LVal, LColor) then
        begin
          AStyle.Fg := LColor;
          AStyle.FgToken := '';
        end
        else
        begin
          Unread(SRes(@SStyleUnknownColorFormat, [LVal]));
        end;
      end;
    end
    else
    if SameText(LProp, 'border-color') then
    begin
      var LToken: string;

      if TryParseTokenValue(LVal, LToken) then
      begin
        AStyle.BorderColorToken := LToken;
        AStyle.BorderColor := clNone;
      end
      else
      begin
        var LColor: TColor;

        if ParseColorValue(LVal, LColor) then
        begin
          AStyle.BorderColor := LColor;
          AStyle.BorderColorToken := '';
        end
        else
        begin
          Unread(SRes(@SStyleUnknownBorderColorFormat, [LVal]));
        end;
      end;
    end
    else
    if SameText(LProp, 'border-width') then
    begin
      var LF: Single;

      if TryParsePxFloat(LVal, LF) then
      begin
        AStyle.BorderWidth := LF;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownBorderWidthFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'border-radius') then
    begin
      var LInt: Integer;

      if TryParsePxInt(LVal, LInt) then
      begin
        AStyle.Radius := LInt;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownBorderRadiusFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'font-family') then
    begin
      AStyle.FontName := FirstFontFamily(LVal);
    end
    else
    if SameText(LProp, 'font-size') then
    begin
      var LInt: Integer;

      if TryParseFontSizePt(LVal, LInt) then
      begin
        AStyle.FontSize := LInt;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownFontSizeFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'font-weight') then
    begin
      { bold, normal, or a number (600 and over is bold: the weights between are not drawn apart) }
      var LWeight: Integer;
      if SameText(LVal, 'bold') or SameText(LVal, 'bolder') then
      begin
        AStyle.FontStyle := AStyle.FontStyle + [fsBold];
        AStyle.FontStyleSet := True;
      end
      else if SameText(LVal, 'normal') or SameText(LVal, 'lighter') then
      begin
        AStyle.FontStyle := AStyle.FontStyle - [fsBold];
        AStyle.FontStyleSet := True;
      end
      else if TryStrToInt(LVal, LWeight) and (LWeight >= 100) and (LWeight <= 900) then
      begin
        if LWeight >= 600 then
          AStyle.FontStyle := AStyle.FontStyle + [fsBold]
        else
          AStyle.FontStyle := AStyle.FontStyle - [fsBold];
        AStyle.FontStyleSet := True;
      end
      else
      begin
        Unread(SRes(@SStyleUnsupportedFontWeightFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'text-decoration') then
    begin
      if SameText(LVal, 'underline') then
      begin
        AStyle.FontStyle := AStyle.FontStyle + [fsUnderline];
        AStyle.FontStyleSet := True;
      end
      else if SameText(LVal, 'line-through') then
      begin
        AStyle.FontStyle := AStyle.FontStyle + [fsStrikeOut];
        AStyle.FontStyleSet := True;
      end
      else if SameText(LVal, 'none') then
      begin
        AStyle.FontStyle := AStyle.FontStyle - [fsUnderline, fsStrikeOut];
        AStyle.FontStyleSet := True;
      end
      else
      begin
        Unread(SRes(@SStyleUnsupportedFontStyleFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'font-style') then
    begin
      if SameText(LVal, 'italic') then
      begin
        AStyle.FontStyle := AStyle.FontStyle + [fsItalic];
        AStyle.FontStyleSet := True;
      end
      else
      begin
        Unread(SRes(@SStyleUnsupportedFontStyleFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'padding') then
    begin
      { one to four values: all, vertical + horizontal, top + horizontal + bottom, top right bottom left }
      var LWords := SplitCssWords(LVal);
      var LSides: array[0..3] of Integer;
      var LOk := (Length(LWords) >= 1) and (Length(LWords) <= 4);
      if LOk then
        for var I := 0 to High(LWords) do
          if not TryParsePxInt(LWords[I], LSides[I]) then
            LOk := False;
      if LOk then
      begin
        case Length(LWords) of
          1: begin LSides[1] := LSides[0]; LSides[2] := LSides[0]; LSides[3] := LSides[0]; end;
          2: begin LSides[2] := LSides[0]; LSides[3] := LSides[1]; end;
          3: LSides[3] := LSides[1];
        end;
        AStyle.PadTop    := LSides[0];
        AStyle.PadRight  := LSides[1];
        AStyle.PadBottom := LSides[2];
        AStyle.PadLeft   := LSides[3];
      end
      else
      begin
        Unread(SRes(@SStyleUnknownPaddingFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'padding-left') then
    begin
      var LInt: Integer;

      if TryParsePxInt(LVal, LInt) then
      begin
        AStyle.PadLeft := LInt;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownPaddingLeftFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'padding-top') then
    begin
      var LInt: Integer;

      if TryParsePxInt(LVal, LInt) then
      begin
        AStyle.PadTop := LInt;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownPaddingTopFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'padding-right') then
    begin
      var LInt: Integer;

      if TryParsePxInt(LVal, LInt) then
      begin
        AStyle.PadRight := LInt;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownPaddingRightFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'padding-bottom') then
    begin
      var LInt: Integer;

      if TryParsePxInt(LVal, LInt) then
      begin
        AStyle.PadBottom := LInt;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownPaddingBottomFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'border') then
    begin
      { shorthand: width, style, color in any order ("none" or a width of 0 draws no border) }
      var LBorderNone := False;
      for var LToken in SplitCssWords(LVal) do
      begin
        var LWidth: Single;
        var LColor: TColor;
        var LTokenName: string;
        if SameText(LToken, 'none') or SameText(LToken, 'hidden') then
        begin
          LBorderNone := True;
        end
        else if SameText(LToken, 'solid') or SameText(LToken, 'dashed') or SameText(LToken, 'dotted') or
          SameText(LToken, 'double') then
        begin
          { the style: solid is what is drawn }
        end
        else if TryParsePxFloat(LToken, LWidth) then
        begin
          AStyle.BorderWidth := LWidth;
        end
        else if TryParseTokenValue(LToken, LTokenName) then
        begin
          AStyle.BorderColorToken := LTokenName;
          AStyle.BorderColor := clNone;
        end
        else if ParseColorValue(LToken, LColor) then
        begin
          AStyle.BorderColor := LColor;
          AStyle.BorderColorToken := '';
        end
        else
        begin
          Unread(SRes(@SStyleUnknownBorderFormat, [LVal]));
        end;
      end;
      if LBorderNone then
      begin
        AStyle.BorderWidth := 0;
      end;
    end
    else
    if SameText(LProp, 'border-style') then
    begin
      if SameText(LVal, 'none') or SameText(LVal, 'hidden') then
      begin
        AStyle.BorderWidth := 0;
      end
      else if not (SameText(LVal, 'solid') or SameText(LVal, 'dashed') or SameText(LVal, 'dotted') or
        SameText(LVal, 'double')) then
      begin
        Unread(SRes(@SStyleUnknownBorderFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'opacity') then
    begin
      var LOpacity: Double;
      var LText := LVal;
      var LScale := 1.0;
      if LText.EndsWith('%') then
      begin
        LText := Trim(Copy(LText, 1, Length(LText) - 1));
        LScale := 0.01;
      end;
      if TryStrToFloat(LText, LOpacity, TFormatSettings.Invariant) and (LOpacity >= 0) and (LOpacity * LScale <= 1) then
      begin
        AStyle.Opacity := LOpacity * LScale;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownOpacityFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'text-align') then
    begin
      if SameText(LVal, 'start') or SameText(LVal, 'left') then
        AStyle.TextAlign := 0
      else if SameText(LVal, 'center') then
        AStyle.TextAlign := 1
      else if SameText(LVal, 'end') or SameText(LVal, 'right') then
        AStyle.TextAlign := 2
      else
        Unread(SRes(@SStyleUnknownTextAlignFormat, [LVal]));
    end
    else
    if SameText(LProp, 'caret-color') then
    begin
      var LColor: TColor;
      if ParseColorValue(LVal, LColor) then
      begin
        AStyle.CaretColor := LColor;
      end
      else
      begin
        Unread(SRes(@SStyleUnknownColorFormat, [LVal]));
      end;
    end
    else
    if SameText(LProp, 'cursor') then
    begin
      AStyle.CursorName := LowerCase(LVal);
    end
    else
    if SameText(LProp, 'transition') then
    begin
      { the controls fade between their states themselves (StateBlend) }
    end
    else
    if SameText(LProp, 'height') or SameText(LProp, 'width') then
    begin
      if AUnread = nil then
      begin
        TLog.Instance.Warn(SRes(@SStyleSizeNotForControlsFormat, [LProp]), 'Vcl.Style');
      end;
    end
    else
    begin
      Unread(SRes(@SStyleUnknownPropertyFormat, [LProp]));
    end;
  end;
end;

{ 색 이름도 토큰도 아닌 낱말 — 실행할 때는 모르는 토큰으로 읽혀 조용히 색이 빠진다.
  주의: 점이 든 이름은 앱의 테마 파일이 더하는 토큰일 수 있어 지나간다(빌드는 그 파일을 읽지 않는다). }
function IsUnknownColorWord(const AWord: string): Boolean;
begin
  var LColor: TColor;
  Result := IsValidTokenName(AWord) and not SameText(AWord, 'transparent') and not TryParseNamedColor(AWord, LColor) and
    not AWord.Contains('.') and not TArray.Contains<string>(ThemeColorTokenNames, AWord);
end;

function StyleValueReads(const AName, AValue: string): Boolean;
begin
  if (SameText(AName, 'color') or SameText(AName, 'fg') or SameText(AName, 'background') or SameText(AName, 'bg') or
    AName.EndsWith('-color', True)) and IsUnknownColorWord(Trim(AValue)) then
  begin
    Exit(False);
  end;

  if SameText(AName, 'border') then
  begin
    for var LWord in SplitCssWords(AValue) do
    begin
      if CharInSet(LWord[1], ['a'..'z', 'A'..'Z']) and IsUnknownColorWord(LWord) and
        not TArray.Contains<string>(['none', 'hidden', 'solid', 'dashed', 'dotted', 'double'], LowerCase(LWord)) then
      begin
        Exit(False);
      end;
    end;
  end;

  var LStyle := Default(TResolvedStyle);
  var LUnread := False;
  ParseDeclarations(AName + ': ' + AValue, LStyle, @LUnread);
  Result := not LUnread;
end;

// 단일 셀렉터 문자열(콤마 분리 전)을 TSelector 로 파싱한다.
// 복합 셀렉터(공백 포함)나 알 수 없는 상태는 AValid=False 반환.
procedure ParseSelector(const ASel: string; out ASelector: TSelector; out AValid: Boolean);
begin
  AValid := False;
  var LTrimmed := Trim(ASel);

  if LTrimmed = '' then
  begin
    Exit;
  end;

  // 공백 포함 시 복합 셀렉터 — 미지원
  if LTrimmed.Contains(' ') then
  begin
    TLog.Instance.Warn(SRes(@SStyleCompoundSelectorUnsupportedFormat, [LTrimmed]), 'Vcl.Style');
    Exit;
  end;

  // `>` `+` `~` 결합자 — 미지원
  if LTrimmed.Contains('>') or LTrimmed.Contains('+') or LTrimmed.Contains('~') then
  begin
    TLog.Instance.Warn(SRes(@SStyleCombinatorSelectorUnsupportedFormat, [LTrimmed]), 'Vcl.Style');
    Exit;
  end;

  // 부분(part) 분리: '::' 뒤를 부분 이름으로 읽는다(예: 'TGrid::line:hover').
  // 상태(':state')는 그대로 남겨 아래 상태 분리 단계가 처리하도록 LTrimmed 를 재구성한다.
  var LPartName := '';
  var LPartIdx := LTrimmed.IndexOf('::');

  if LPartIdx >= 0 then
  begin
    var LAfterPart := Copy(LTrimmed, LPartIdx + 3, MaxInt);
    var LPartEnd := LAfterPart.IndexOf(':');

    if LPartEnd >= 0 then
    begin
      LPartName := Copy(LAfterPart, 1, LPartEnd);
      LTrimmed  := Copy(LTrimmed, 1, LPartIdx) + Copy(LAfterPart, LPartEnd + 1, MaxInt);
    end
    else
    begin
      LPartName := LAfterPart;
      LTrimmed  := Copy(LTrimmed, 1, LPartIdx);
    end;

    if LPartName = '' then
    begin
      TLog.Instance.Warn(SRes(@SStyleEmptyPartNameFormat, [ASel]), 'Vcl.Style');
      Exit;
    end;

    // 이중 부분 구분자 감지: 첫 '::' 를 걷어낸 뒤에도 '::' 가 남아 있으면(예: 'TGrid::a::b')
    // 부분은 하나만 지정할 수 있는데 '::' 를 두 번 썼다는 뜻이다. 이 상태로 두면 아래 상태
    // 분리 단계가 남은 "::b" 를 상태값으로 오인해 "알 수 없는 상태" 로 잘못 진단하므로,
    // 진짜 원인(이중 '::')을 여기서 먼저 짚어 준다.
    if LTrimmed.Contains('::') then
    begin
      TLog.Instance.Warn(SRes(@SStyleDuplicatePartSeparatorFormat, [ASel]), 'Vcl.Style');
      Exit;
    end;

    // 형식 검증: 부분 이름은 클래스명과 동일한 문자 집합(영문/숫자/하이픈/밑줄) 허용
    var LPartOk := True;

    for var LCh in LPartName do
    begin
      if not CharInSet(LCh, ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      begin
        LPartOk := False;
        Break;
      end;
    end;

    if not LPartOk then
    begin
      TLog.Instance.Warn(SRes(@SStyleInvalidPartNameFormat, [LPartName]), 'Vcl.Style');
      Exit;
    end;
  end;

  // 상태 분리: ':' 로 분할
  var LStateStr := '';
  var LBase := LTrimmed;
  var LColonIdx := LTrimmed.IndexOf(':');

  if LColonIdx >= 0 then
  begin
    LBase     := Trim(Copy(LTrimmed, 1, LColonIdx));
    LStateStr := Trim(Copy(LTrimmed, LColonIdx + 2, MaxInt));
  end;

  // 상태 해석
  var LState: TControlStyleState;

  if LStateStr = '' then
  begin
    LState := ssNormal;
  end
  else
  if SameText(LStateStr, 'hover') then
  begin
    LState := ssHover;
  end
  else
  if SameText(LStateStr, 'focus') then
  begin
    LState := ssFocus;
  end
  else
  if SameText(LStateStr, 'pressed') then
  begin
    LState := ssPressed;
  end
  else
  if SameText(LStateStr, 'disabled') then
  begin
    LState := ssDisabled;
  end
  else
  if SameText(LStateStr, 'checked') then
  begin
    LState := ssChecked;
  end
  else
  if SameText(LStateStr, 'selected') then
  begin
    LState := ssSelected;
  end
  else
  begin
    TLog.Instance.Warn(SRes(@SStyleUnknownStateFormat, [LStateStr]), 'Vcl.Style');
    Exit;
  end;

  // 타입명/클래스 분리: '.' 위치 기준
  var LTypeName := '';
  var LStyleClass := '';
  var LDotIdx := LBase.IndexOf('.');

  if LDotIdx < 0 then
  begin
    // '.' 없음 — 전체가 타입명 또는 빈 문자열(전체 와일드카드)
    LTypeName := LBase;
  end
  else
  if LDotIdx = 0 then
  begin
    // '.클래스' 형태
    LStyleClass := Copy(LBase, 2, MaxInt);
  end
  else
  begin
    // '타입.클래스' 형태
    LTypeName   := Copy(LBase, 1, LDotIdx);
    LStyleClass := Copy(LBase, LDotIdx + 2, MaxInt);
  end;

  // 형식 검증: 타입명은 영문/숫자/밑줄만 허용(Delphi 식별자 문자)
  if LTypeName <> '' then
  begin
    var LTypeOk := True;

    for var LCh in LTypeName do
    begin
      if not CharInSet(LCh, ['a'..'z', 'A'..'Z', '0'..'9', '_']) then
      begin
        LTypeOk := False;
        Break;
      end;
    end;

    if not LTypeOk then
    begin
      TLog.Instance.Warn(SRes(@SStyleInvalidTypeNameFormat, [LTypeName]), 'Vcl.Style');
      Exit;
    end;
  end;

  // 형식 검증: 클래스명은 영문/숫자/하이픈/밑줄 허용(CSS 클래스 문자)
  if LStyleClass <> '' then
  begin
    var LClassOk := True;

    for var LCh in LStyleClass do
    begin
      if not CharInSet(LCh, ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      begin
        LClassOk := False;
        Break;
      end;
    end;

    if not LClassOk then
    begin
      TLog.Instance.Warn(SRes(@SStyleInvalidClassNameFormat, [LStyleClass]), 'Vcl.Style');
      Exit;
    end;
  end;

  ASelector.TypeName   := LTypeName;
  ASelector.StyleClass := LStyleClass;
  ASelector.PartName   := LPartName;
  ASelector.State      := LState;
  AValid := True;
end;

procedure TStyleSheet.Parse(const ACss: string);
begin
  FRules.Clear;

  // 주석 제거
  var LClean := RemoveCssComments(ACss);

  // 소스 순서 카운터
  var LOrder := 0;

  // 블록 단위 스캔: { } 균형 탐색
  var LI := 1;
  var LLen := Length(LClean);

  while LI <= LLen do
  begin
    // '@' 규칙(@media 등) — 블록 전체 skip
    if LClean[LI] = '@' then
    begin
      // '{' 탐색 후 균형 닫기
      while (LI <= LLen) and (LClean[LI] <> '{') do
      begin
        Inc(LI);
      end;

      if LI > LLen then
      begin
        Break;
      end;

      // 중첩 깊이 카운트로 안전하게 닫기
      var LDepth := 1;
      Inc(LI);

      while (LI <= LLen) and (LDepth > 0) do
      begin
        if LClean[LI] = '{' then
        begin
          Inc(LDepth);
        end
        else
        if LClean[LI] = '}' then
        begin
          Dec(LDepth);
        end;

        Inc(LI);
      end;

      Continue;
    end;

    // '{' 탐색 — 셀렉터부 수집
    var LBlockStart := LI;

    while (LI <= LLen) and (LClean[LI] <> '{') do
    begin
      Inc(LI);
    end;

    if LI > LLen then
    begin
      Break;
    end;

    var LSelectorPart := Trim(Copy(LClean, LBlockStart, LI - LBlockStart));
    Inc(LI); // '{' 소비

    // '}' 탐색 — 선언부 수집(중첩 없음 가정, 깨진 CSS 도 안전하게)
    var LDeclStart := LI;

    while (LI <= LLen) and (LClean[LI] <> '}') do
    begin
      Inc(LI);
    end;

    var LDeclPart := Trim(Copy(LClean, LDeclStart, LI - LDeclStart));

    if LI <= LLen then
    begin
      Inc(LI); // '}' 소비
    end;

    // 셀렉터부가 비어 있으면 skip
    if LSelectorPart = '' then
    begin
      Continue;
    end;

    // 선언부 파싱(공유 스타일 — 콤마 셀렉터 모두 동일)
    var LStyle := EmptyStyle;
    ParseDeclarations(LDeclPart, LStyle);

    // 콤마 분리 셀렉터 처리
    var LSelectorList := LSelectorPart.Split([',']);

    for var LSelStr in LSelectorList do
    begin
      var LSelector: TSelector;
      var LValid: Boolean;
      ParseSelector(LSelStr, LSelector, LValid);

      if not LValid then
      begin
        Continue;
      end;

      var LRule: TStyleRule;
      LRule.Sel   := LSelector;
      LRule.Style := LStyle;
      LRule.Order := LOrder;
      Inc(LOrder);
      FRules.Add(LRule);
    end;
  end;
end;

{$ENDREGION}

// ---------------------------------------------------------------------------
// TStyleManager
// ---------------------------------------------------------------------------

{$REGION 'TStyleManager'}

class destructor TStyleManager.Destroy;
begin
  FInstance.Free;
end;

constructor TStyleManager.Create;
begin
  inherited Create;

  // 내장 기본 시트 — 별도 슬롯에 1회 로드. FSheet(앱 전역 시트)와 분리해 두어야
  // LoadFromText 가 FSheet 를 통째로 교체(Parse 는 FRules.Clear 로 시작)해도
  // 기본값이 함께 사라지지 않는다.
  FBaseSheet := TStyleSheet.Create;
  FBaseSheet.Parse(DefaultStyleSheetCss);

  // 프리셋 시트 — ApplyPreset 이 호출되기 전까지는 비어 있다.
  FPresetSheet := TStyleSheet.Create;
  FPresets := TDictionary<string, TPresetEntry>.Create;

  FUtilitySheet := TStyleSheet.Create;
  FUtilitySheet.Parse(UtilitySheet);

  FSheet := TStyleSheet.Create;
  FCache := TDictionary<string, TResolvedStyle>.Create;
end;

destructor TStyleManager.Destroy;
begin
  FBaseSheet.Free;
  FPresetSheet.Free;
  FUtilitySheet.Free;
  FPresets.Free;
  FSheet.Free;
  FCache.Free;
  inherited Destroy;
end;

class function TStyleManager.Instance: TStyleManager;
begin
  if FInstance = nil then
  begin
    FInstance := TStyleManager.Create;

    { 내장 프리셋 등록 — 앱이 쓰는 것과 똑같은 RegisterPreset 을 그대로 호출한다.
      주의: FInstance 를 먼저 대입한 뒤에 불러야 한다 — RegisterPreset 내부의 Instance 조회가
      FInstance=nil 을 다시 보고 Create 를 또 부르는 무한 재귀를 막기 위해서다. }
    { 주의: 프리셋은 <b>모양 규칙</b>만 담는다 — 색은 테마 몫이다. 최종 사용자에게 보이는
      'Windows 11 Dark' 같은 한 벌 항목은 <b>테마</b>가 이 프리셋을 지목해 만든다
      (Vcl.Themes 의 테마 변형 참조). 그래서 선택 목록은 테마 하나뿐이다. }
    RegisterPreset('win11', 'Windows 11', Win11PresetCss);
    RegisterPreset('flat', 'Flat', FlatPresetCss);
  end;

  Result := FInstance;
end;

class procedure TStyleManager.RegisterPreset(const AName, ADisplayName, ACss: string);
begin
  var LEntry: TPresetEntry;
  LEntry.DisplayName := ADisplayName;
  LEntry.Css := ACss;

  // AddOrSetValue — 같은 이름 재등록은 갱신(덮어쓰기). 내장 이름과 겹치는 앱 프리셋도
  // 이 규칙을 그대로 따른다(특별 취급 없음).
  Instance.FPresets.AddOrSetValue(AName, LEntry);
end;

class procedure TStyleManager.ApplyPreset(const AName: string);
begin
  var LEntry: TPresetEntry;

  if not Instance.FPresets.TryGetValue(AName, LEntry) then
  begin
    TLog.Instance.Warn(SRes(@SStyleUnregisteredPresetFormat, [AName]), 'Vcl.Style');
    Exit;
  end;

  // Parse 는 FRules.Clear 로 시작한다 — 이전에 적용해 둔 프리셋(있었다면)이 여기서
  // 함께 지워진다. 프리셋은 레이어가 아니라 대안이므로 이게 맞다(클래스 헤더 참조).
  Instance.FPresetSheet.Parse(LEntry.Css);
  Instance.FActivePreset := AName;
  Instance.FCache.Clear;
  { FSheetGen 을 재사용 — TCustomControl/TGraphicControl 의 CachedResolvedStyle 이
    이미 SheetGeneration 을 무효화 스탬프로 비교하므로, 프리셋 전환도 같은 카운터를
    올리면 별도 필드 없이 컨트롤 측 캐시까지 함께 무효화된다(LoadFromText 와 동일 패턴). }
  Inc(Instance.FSheetGen);
end;

class function TStyleManager.PresetNames: TArray<string>;
begin
  Result := Instance.FPresets.Keys.ToArray;
end;

class function TStyleManager.PresetDisplayName(const AName: string): string;
begin
  var LEntry: TPresetEntry;
  if Instance.FPresets.TryGetValue(AName, LEntry) and (LEntry.DisplayName <> '') then
  begin
    Result := LEntry.DisplayName;
    Exit;
  end;

  Result := AName;
end;

class function TStyleManager.ActivePreset: string;
begin
  Result := Instance.FActivePreset;
end;

class procedure TStyleManager.ClearPreset;
begin
  if Instance.FActivePreset = '' then
  begin
    Exit;
  end;

  { 빈 CSS 를 파싱하면 FRules.Clear 만 남는다 — 별도 해제 경로를 만들지 않는다. }
  Instance.FPresetSheet.Parse('');
  Instance.FActivePreset := '';
  Instance.FCache.Clear;
  Inc(Instance.FSheetGen);
end;

procedure TStyleManager.LoadFromText(const ACss: string);
begin
  FSheet.Parse(ACss);
  FCache.Clear;
  // 세대 증가 — 컨트롤 측 결과 캐시(TCustomControl.FStyleCache 등)가 이 값을 읽어
  // 자신의 캐시가 옛 앱 시트 기준으로 만들어졌음을 감지하고 다시 해석하게 한다.
  Inc(FSheetGen);
end;

procedure TStyleManager.LoadFromFile(const APath: string);
begin
  if not TFile.Exists(APath) then
  begin
    Exit;
  end;

  LoadFromText(TFile.ReadAllText(APath));
end;

// 레지스트리 HKCU\Software\SuperCom\Vcl.Style\DesignStyleSheet 값을 읽는다. 없으면 ''.
{ 디자인 설정 하나를 레지스트리에서 읽는다(값 이름만 다르고 경로·처리는 같다). }
function ReadDesignSettingFromRegistry(const AValueName: string): string;
begin
  Result := '';

  var LReg := TRegistry.Create(KEY_READ);
  try
    LReg.RootKey := HKEY_CURRENT_USER;

    if LReg.OpenKeyReadOnly('Software\SuperCom\Vcl.Style') then
    begin
      try
        if LReg.ValueExists(AValueName) then
        begin
          Result := LReg.ReadString(AValueName);
        end;
      finally
        LReg.CloseKey;
      end;
    end;
  finally
    LReg.Free;
  end;
end;

procedure TStyleManager.EnsureDesignLoaded;
begin
  // 이미 로드 시도했으면 재시도하지 않음(매 Paint 마다 호출되므로 1회로 제한)
  if FDesignLoaded then
  begin
    Exit;
  end;

  // 어떤 경로로 끝나든 재시도 방지 플래그를 먼저 세운다.
  FDesignLoaded := True;

  { 디자인 테마 — 이름 우선순위도 시트와 같다(프로퍼티 → env → 레지스트리).
    주의: 테마를 먼저 적용한다. 테마가 지목한 프리셋이 얹힌 <b>뒤</b>에 앱 전역 시트를 읽어야
      캐스케이드 순서(기본 < 프리셋 < 앱 시트)가 런타임과 같아진다. }
  var LTheme := DesignThemeName;

  if LTheme = '' then
  begin
    LTheme := GetEnvironmentVariable('LUMI_DESIGN_THEME');
  end;

  if LTheme = '' then
  begin
    LTheme := ReadDesignSettingFromRegistry('DesignTheme');
  end;

  if LTheme <> '' then
  begin
    { UseTheme 이 색·metric 과 프리셋을 함께 올리고 관찰자에게 통지한다 —
      디자이너의 열린 폼들이 그 통지로 다시 그린다.
      주의: SetThemeByName 이 아니다 — 그것은 이 프로세스(IDE)의 Application.ColorScheme 까지 바꾼다. }
    TThemeManager.Instance.UseTheme(LTheme);
  end;

  { 디자인 밀도 — 새로 놓는 컨트롤의 기본 크기를 정한다. }
  var LDensityName := DesignDensityName;

  if LDensityName = '' then
  begin
    LDensityName := GetEnvironmentVariable('LUMI_DESIGN_DENSITY');
  end;

  if LDensityName = '' then
  begin
    LDensityName := ReadDesignSettingFromRegistry('DesignDensity');
  end;

  var LDensity := TDensity.FromString(LDensityName);
  if LDensity <> cdDefault then
  begin
    ControlDensity := LDensity;
  end;

  // 경로 우선순위: DesignStyleSheetPath → env → 레지스트리
  var LPath := DesignStyleSheetPath;

  if LPath = '' then
  begin
    LPath := GetEnvironmentVariable('LUMI_DESIGN_STYLESHEET');
  end;

  if LPath = '' then
  begin
    LPath := ReadDesignSettingFromRegistry('DesignStyleSheet');
  end;

  if (LPath <> '') and TFile.Exists(LPath) then
  begin
    LoadFromFile(LPath);
  end;
end;

procedure TStyleManager.ResetDesignLoaded;
begin
  FDesignLoaded := False;
  LoadFromText('');
end;

// 클래스의 조상 체인 클래스명 배열을 수집(깊이 0 = AClass, ClassParent 따라 nil 까지).
function BuildAncestorNames(AClass: TClass): TArray<string>;
begin
  var LList := TList<string>.Create;
  try
    var LCur := AClass;

    while LCur <> nil do
    begin
      LList.Add(LCur.ClassName);
      LCur := LCur.ClassParent;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

// 셀렉터가 (조상 타입명 배열, AClassList, 부분 이름, 상태 무관)에 매칭되는지 판정.
// 매칭이면 특이도(부분 +1500 + 클래스 +1000 + 타입 +(100-깊이)), 미매칭이면 -1.
// ATypeNames 인덱스 0 = 실제 클래스 → 깊이가 작을수록 더 파생됨 → 우선순위 높음.
function TStyleManager.Specificity(const ASel: TSelector;
  const ATypeNames: TArray<string>; const AClassList: TArray<string>; const APart: string): Integer;
begin
  // 부분(part) 격리 게이트: 요청된 부분(APart)과 셀렉터의 PartName 이 정확히 일치해야만
  // 이 규칙이 후보가 된다. 부분 없는 규칙(PartName='')은 부분 조회(APart<>'')에 적용되지
  // 않고, 부분 있는 규칙은 프레임 조회(APart='')에 적용되지 않는다 — 양방향 격리.
  if not SameText(ASel.PartName, APart) then
  begin
    Exit(-1);
  end;

  // 타입명 조건: 셀렉터 타입이 지정됐으면 조상 체인 어딘가에 일치해야 함(is-a)
  var LTypeDepth := -1;

  if ASel.TypeName <> '' then
  begin
    for var I := 0 to High(ATypeNames) do
    begin
      if SameText(ASel.TypeName, ATypeNames[I]) then
      begin
        LTypeDepth := I;
        Break;
      end;
    end;

    if LTypeDepth < 0 then
    begin
      Exit(-1);
    end;
  end;

  // 클래스 조건: 셀렉터 클래스가 지정됐으면 AClassList 에 포함돼야 함
  if ASel.StyleClass <> '' then
  begin
    var LFound := False;

    for var LCls in AClassList do
    begin
      if SameText(LCls, ASel.StyleClass) then
      begin
        LFound := True;
        Break;
      end;
    end;

    if not LFound then
    begin
      Exit(-1);
    end;
  end;

  // 특이도: 부분 +1500(클래스보다 강함 — "어느 요소인가"는 타입에 가깝고 클래스보다
  // 우선한다), 클래스 +1000(항상 타입을 이김), 타입 +(100 - 깊이).
  // 상태는 여기 관여하지 않는다 — MergeSheetInto 의 2단계 병합(상태 규칙을 normal 위에
  // 무조건 덮어씀)이 상태를 부분/클래스/타입보다 구조적으로 항상 강하게 만든다.
  // exact 타입(깊이 0) > 더 얕은 조상 타입(깊이 큼). type.class 가 최고.
  Result := 0;

  if ASel.PartName <> '' then
  begin
    Inc(Result, 1500);
  end;

  if ASel.StyleClass <> '' then
  begin
    Inc(Result, 1000);
  end;

  if ASel.TypeName <> '' then
  begin
    var LDepth := LTypeDepth;

    if LDepth > 99 then
    begin
      LDepth := 99;
    end;

    Inc(Result, 100 - LDepth);
  end;
end;

// 클래스 목록을 소문자 + 공백토큰 정렬로 정규화(캐시 키 전용).
// 'primary danger' 와 'danger primary', 'Primary' 가 같은 키가 되도록 한다.
function NormalizeClasses(const AClasses: string): string;
begin
  var LTokens := AClasses.ToLower.Split([' '], TStringSplitOptions.ExcludeEmpty);
  TArray.Sort<string>(LTokens);
  Result := string.Join(' ', LTokens);
end;

procedure TStyleManager.MergeSheetInto(var ABase: TResolvedStyle; ASheet: TStyleSheet;
  const ATypeNames: TArray<string>; const AClassList: TArray<string>; AState: TControlStyleState; const APart: string);
begin
  if ASheet = nil then
  begin
    Exit;
  end;

  // 단계 1: ssNormal 규칙을 특이도+Order 순으로 누적
  // 단계 2: AState <> ssNormal 이면 AState 규칙을 그 위에 누적
  var LNormalRules: TList<TPair<Integer, Integer>>;
  var LStateRules: TList<TPair<Integer, Integer>>;
  LNormalRules := TList<TPair<Integer, Integer>>.Create;
  LStateRules  := TList<TPair<Integer, Integer>>.Create;
  try
    for var I := 0 to ASheet.Rules.Count - 1 do
    begin
      var LRule := ASheet.Rules[I];
      var LSpec := Specificity(LRule.Sel, ATypeNames, AClassList, APart);

      if LSpec < 0 then
      begin
        Continue;
      end;

      if LRule.Sel.State = ssNormal then
      begin
        LNormalRules.Add(TPair<Integer, Integer>.Create(LSpec, I));
      end
      else
      if LRule.Sel.State = AState then
      begin
        LStateRules.Add(TPair<Integer, Integer>.Create(LSpec, I));
      end;
    end;

    // (특이도 ASC, Order ASC) 정렬 — 낮은 것부터 덮어써야 높은 것이 최종 우선
    LNormalRules.Sort(TComparer<TPair<Integer, Integer>>.Construct(
      function(const A, B: TPair<Integer, Integer>): Integer
      begin
        if A.Key <> B.Key then
        begin
          Result := A.Key - B.Key;
        end
        else
        begin
          Result := A.Value - B.Value;
        end;
      end));

    // 단계 1: normal 규칙 누적
    for var LPair in LNormalRules do
    begin
      MergeStyle(ABase, ASheet.Rules[LPair.Value].Style);
    end;

    // 단계 2: 상태 규칙 누적(ssNormal 이 아닐 때만)
    if AState <> ssNormal then
    begin
      LStateRules.Sort(TComparer<TPair<Integer, Integer>>.Construct(
        function(const A, B: TPair<Integer, Integer>): Integer
        begin
          if A.Key <> B.Key then
          begin
            Result := A.Key - B.Key;
          end
          else
          begin
            Result := A.Value - B.Value;
          end;
        end));

      for var LPair in LStateRules do
      begin
        MergeStyle(ABase, ASheet.Rules[LPair.Value].Style);
      end;
    end;
  finally
    LNormalRules.Free;
    LStateRules.Free;
  end;
end;

function TStyleManager.ResolveCore(const ATypeNames: TArray<string>;
  const AClasses: string; AState: TControlStyleState; AScopeSheet: TStyleSheet;
  AScopeGen: Integer; const APart: string): TResolvedStyle;
begin
  { FCache 키에 ThemeGeneration 이 들어가므로, 테마를 전환할 때마다 이전 세대로 만든
    항목은 다시는 조회되지 않는데 지금까지는 LoadFromText/ApplyPreset(FSheetGen 변경)
    에서만 FCache 를 비웠다 — 시트를 다시 로드하지 않고 다크/라이트만 반복 토글하는
    세션에서는 죽은 항목이 영영 쌓인다. 여기서 관측한 세대가 바뀌었으면 통째로 비운다. }
  var LThemeGen := ThemeGeneration;

  if FCacheThemeGen <> LThemeGen then
  begin
    FCache.Clear;
    FCacheThemeGen := LThemeGen;
  end;

  // 캐시 키 생성 — 타입명 배열을 '>' 로 조인해 타입 부분 구성.
  // 문자열 경로(단일명 'TButton')와 TClass 경로(전체 체인 'TButton>...')가
  // 서로 다른 키가 되어 충돌하지 않는다. 클래스는 정규화(소문자 + 토큰 정렬)해 동치 키 통합.
  // 폼 스코프 세대(AScopeGen)를 키에 포함해 스코프별 결과를 분리한다.
  // ThemeGeneration 도 포함 — 안 넣으면 테마를 바꿔도 token() 이 풀어낸 옛 색을
  // 캐시가 계속 돌려준다(팔레트가 바뀌어도 캐시 키가 그대로라 무효화가 안 됨).
  // 부분 이름(APart)은 'part:' 접두로 별도 구획을 만들어 키에 포함한다 — 접두 없이
  // 그냥 이어 붙이면 부분 이름 'x'와 스타일 클래스 이름 'x'가 우연히 같은 문자열을
  // 만들어 키가 겹칠 수 있으므로, 구획 경계를 명시해 충돌을 원천 차단한다.
  var LTypeKey := string.Join('>', ATypeNames);
  var LKey := LTypeKey + '|' + NormalizeClasses(AClasses) + '|' +
    IntToStr(Ord(AState)) + '|' + IntToStr(AScopeGen) + '|' + IntToStr(LThemeGen) +
    '|part:' + APart;

  if FCache.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  // 공백 기준 클래스 분리(빈 항목 제거)
  var LRawClasses := AClasses.Split([' ']);
  var LClassCount := 0;

  for var LCls in LRawClasses do
  begin
    if LCls <> '' then
    begin
      Inc(LClassCount);
    end;
  end;

  var LClassList: TArray<string>;
  SetLength(LClassList, LClassCount);
  var LIdx := 0;

  for var LCls in LRawClasses do
  begin
    if LCls <> '' then
    begin
      LClassList[LIdx] := LCls;
      Inc(LIdx);
    end;
  end;

  // 빈 스타일에서 시작 — 캐스케이드 순서: 내장 기본 시트 → 프리셋(현재 비어있음) →
  // 앱 전역 시트 → 폼-로컬 스코프 시트. 뒤가 앞을 이긴다(MergeStyle 이 설정된 필드만 덮어씀).
  Result := EmptyStyle;
  MergeSheetInto(Result, FBaseSheet, ATypeNames, LClassList, AState, APart);
  MergeSheetInto(Result, FPresetSheet, ATypeNames, LClassList, AState, APart);
  { 유틸리티 규칙은 모두 클래스 하나짜리: 클래스가 없으면 볼 것이 없다 }
  if LClassCount > 0 then
  begin
    MergeSheetInto(Result, FUtilitySheet, ATypeNames, LClassList, AState, APart);
  end;
  MergeSheetInto(Result, FSheet, ATypeNames, LClassList, AState, APart);
  MergeSheetInto(Result, AScopeSheet, ATypeNames, LClassList, AState, APart);

  { 캐스케이드가 끝난 뒤 마지막으로 token() 참조를 Theme() 로 푼다 — 캐시에 넣기 전.
    시트 자체는 토큰 이름만 들고 있으므로(파싱 시점에 색으로 굳히지 않음),
    여기서 매번 현재 팔레트를 조회해야 다크/라이트 전환이 살아 있다. }
  if Result.BgToken <> '' then
  begin
    Result.Bg := Theme(Result.BgToken);
  end;

  if Result.FgToken <> '' then
  begin
    Result.Fg := Theme(Result.FgToken);
  end;

  if Result.BorderColorToken <> '' then
  begin
    Result.BorderColor := Theme(Result.BorderColorToken);
  end;

  // 캐시 저장
  FCache.Add(LKey, Result);
end;

function TStyleManager.Resolve(const ATypeName, AClasses: string;
  AState: TControlStyleState; AScopeSheet: TStyleSheet; AScopeGen: Integer; const APart: string): TResolvedStyle;
begin
  // 문자열 오버로드 = 정확매칭(단일 원소 배열) — 기존 호출/테스트 호환.
  Result := ResolveCore([ATypeName], AClasses, AState, AScopeSheet, AScopeGen, APart);
end;

function TStyleManager.Resolve(AClass: TClass; const AClasses: string;
  AState: TControlStyleState; AScopeSheet: TStyleSheet; AScopeGen: Integer; const APart: string): TResolvedStyle;
begin
  // 클래스 오버로드 = is-a 매칭(조상 체인 전체).
  Result := ResolveCore(BuildAncestorNames(AClass), AClasses, AState, AScopeSheet, AScopeGen, APart);
end;

{$ENDREGION}

var
  StyleResStrings: array[0..24] of TResStringItem;

initialization
  StyleResStrings[0].Res := @SStylePartAlphaUnsupportedFormat; StyleResStrings[0].Name := 'SStylePartAlphaUnsupportedFormat';
  StyleResStrings[1].Res := @SStyleUnknownBackgroundFormat; StyleResStrings[1].Name := 'SStyleUnknownBackgroundFormat';
  StyleResStrings[2].Res := @SStyleUnknownColorFormat; StyleResStrings[2].Name := 'SStyleUnknownColorFormat';
  StyleResStrings[3].Res := @SStyleUnknownBorderColorFormat; StyleResStrings[3].Name := 'SStyleUnknownBorderColorFormat';
  StyleResStrings[4].Res := @SStyleUnknownBorderWidthFormat; StyleResStrings[4].Name := 'SStyleUnknownBorderWidthFormat';
  StyleResStrings[5].Res := @SStyleUnknownBorderRadiusFormat; StyleResStrings[5].Name := 'SStyleUnknownBorderRadiusFormat';
  StyleResStrings[6].Res := @SStyleUnknownFontSizeFormat; StyleResStrings[6].Name := 'SStyleUnknownFontSizeFormat';
  StyleResStrings[7].Res := @SStyleUnsupportedFontWeightFormat; StyleResStrings[7].Name := 'SStyleUnsupportedFontWeightFormat';
  StyleResStrings[8].Res := @SStyleUnsupportedFontStyleFormat; StyleResStrings[8].Name := 'SStyleUnsupportedFontStyleFormat';
  StyleResStrings[9].Res := @SStylePaddingNotRenderedYet; StyleResStrings[9].Name := 'SStylePaddingNotRenderedYet';
  StyleResStrings[10].Res := @SStyleUnknownPaddingFormat; StyleResStrings[10].Name := 'SStyleUnknownPaddingFormat';
  StyleResStrings[11].Res := @SStyleUnknownPaddingLeftFormat; StyleResStrings[11].Name := 'SStyleUnknownPaddingLeftFormat';
  StyleResStrings[12].Res := @SStyleUnknownPaddingTopFormat; StyleResStrings[12].Name := 'SStyleUnknownPaddingTopFormat';
  StyleResStrings[13].Res := @SStyleUnknownPaddingRightFormat; StyleResStrings[13].Name := 'SStyleUnknownPaddingRightFormat';
  StyleResStrings[14].Res := @SStyleUnknownPaddingBottomFormat; StyleResStrings[14].Name := 'SStyleUnknownPaddingBottomFormat';
  StyleResStrings[15].Res := @SStyleUnknownPropertyFormat; StyleResStrings[15].Name := 'SStyleUnknownPropertyFormat';
  StyleResStrings[16].Res := @SStyleCompoundSelectorUnsupportedFormat; StyleResStrings[16].Name := 'SStyleCompoundSelectorUnsupportedFormat';
  StyleResStrings[17].Res := @SStyleCombinatorSelectorUnsupportedFormat; StyleResStrings[17].Name := 'SStyleCombinatorSelectorUnsupportedFormat';
  StyleResStrings[18].Res := @SStyleEmptyPartNameFormat; StyleResStrings[18].Name := 'SStyleEmptyPartNameFormat';
  StyleResStrings[19].Res := @SStyleDuplicatePartSeparatorFormat; StyleResStrings[19].Name := 'SStyleDuplicatePartSeparatorFormat';
  StyleResStrings[20].Res := @SStyleInvalidPartNameFormat; StyleResStrings[20].Name := 'SStyleInvalidPartNameFormat';
  StyleResStrings[21].Res := @SStyleUnknownStateFormat; StyleResStrings[21].Name := 'SStyleUnknownStateFormat';
  StyleResStrings[22].Res := @SStyleInvalidTypeNameFormat; StyleResStrings[22].Name := 'SStyleInvalidTypeNameFormat';
  StyleResStrings[23].Res := @SStyleInvalidClassNameFormat; StyleResStrings[23].Name := 'SStyleInvalidClassNameFormat';
  StyleResStrings[24].Res := @SStyleUnregisteredPresetFormat; StyleResStrings[24].Name := 'SStyleUnregisteredPresetFormat';
  RegisterLangStrings('Vcl.Style', StyleResStrings);
  { 주의: 테마가 지목한 모양 프리셋을 적용하는 훅을 꽂는다.
    `Vcl.Style` 이 `Vcl.Themes` 을 uses 하므로 반대 방향 호출은 순환이다 — 그래서 테마는 신호만
    보내고 실제 적용은 여기서 한다(후기 바인딩). 이 유닛이 링크되지 않은 앱에서는 훅이 nil 이라
    테마가 색만 바꾸고 조용히 넘어간다. }
  ThemeStylePresetApplier :=
    procedure(AName: string)
    begin
      if AName = '' then
      begin
        TStyleManager.ClearPreset;
      end
      else
      begin
        TStyleManager.ApplyPreset(AName);
      end;
    end;

finalization
  ThemeStylePresetApplier := nil;
  UnregisterLangStrings(StyleResStrings);

end.
