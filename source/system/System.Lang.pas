/// <summary>
///   다국어 지원 모듈. 외부 .lang 파일 기반. 클래스 싱글턴 TLang.Instance 로 구성하며,
///   기존 SLang/SLangDef 등 자유함수는 Instance 로 위임하는 얇은 래퍼로 하위호환 유지한다.
/// </summary>
unit System.Lang;

interface

{$REGION 'uses'}
uses
  { [platform] the plain names (a ui unit; the IDE's profile maps System.* onto them as well) }
  SysUtils,
  Classes,
  System.IOUtils,
  SyncObjs,
  System.Internal.OsApi,
  Math,
  Generics.Collections,
  Generics.Defaults;
{$ENDREGION}

type
  /// <summary>
  ///   <c>resourcestring</c> 하나를 그 주소(<see cref="PResStringRec"/>)와 등록 키 이름으로 짝짓는 항목.
  ///   생성기가 유닛의 <c>resourcestring</c> 블록을 훑어 이 배열을 만들어 <see cref="RegisterLangStrings"/> 에 넘긴다.
  /// </summary>
  TResStringItem = record
    /// <summary><c>@문자열상수</c> 로 얻는 리소스 문자열 주소. 프로세스 내내 고유·불변이라 딕셔너리 키로 쓴다.</summary>
    Res: PResStringRec;
    /// <summary>유닛 내 식별자 이름(예: <c>SFileNotFound</c>). 최종 키는 <c>유닛명.Name</c>.</summary>
    Name: string;
  end;

  /// <summary>프로그램에 들어 있는 문구 — 언어 코드와 .lang 파일의 내용.</summary>
  TBuiltinLang = record
    Code: string;
    Text: string;
  end;

  /// <summary>다국어(i18n) 싱글턴. 스레드세이프. Instance 로 접근.</summary>
  TLang = class
  strict private
    class var FInstance: TLang;
    class constructor Create;
    class destructor Destroy;
  private
    FAutoLoaded: Boolean;                         // 기본 언어 파일 자동 로드를 이미 시도했는지. FLock 보호
    FLangCode: string;
    FLangName: string;
    FLock: TObject;                              // 쓰는 쪽끼리의 직렬화(재진입 System.TMonitor)
    FMap: TDictionary<string, string>;
    { 주의: 조회(SLang·SRes)는 FLock 을 잡지 않고 <b>FReadLock 의 읽기 잠금만</b> 잡는다 — 화면을 그리는
      스레드와 워커들이 한 줄로 서지 않게 하려는 것이다. 그래서 FMap·FResCache 를 고치는 쪽은
      FLock 을 쥔 채 FReadLock 의 쓰기 잠금까지 잡는다(순서는 언제나 FLock 먼저). }
    FReadLock: TLightweightMREW;
    { resourcestring 주소 → 지금 언어로 푼 최종 글자(번역문 또는 컴파일된 원문). 등록된 주소만 담는다.
      사전·등록표·추적 설정이 바뀌면 통째로 비운다. FReadLock 보호 }
    FResCache: TDictionary<PResStringRec, string>;
    FMissingKeys: TDictionary<string, Boolean>;  // 미싱 키 수집(지연 생성). FLock 보호
    FObserverSeq: Integer;                        // 옵저버 핸들 시퀀스. FLock 보호
    FObservers: TDictionary<Integer, TProc>;      // 핸들→콜백. FLock 보호(콜백 비교 대신 핸들로 관리)
    FResMap: TDictionary<PResStringRec, string>;  // resourcestring 주소→등록키(유닛명.식별자). FLock 보호
    FTrackMissing: Boolean;
    FBuiltins: TArray<TBuiltinLang>;              // 라이브러리가 등록한 내장 문구. FLock 보호
    FFolders: TArray<string>;                     // 앱의 data\lang 다음에 읽는 폴더(AddFolder). FLock 보호
    FFallbacks: TArray<string>;                   // 없는 문구를 채울 언어, 먼저 볼 것부터(Fallbacks). FLock 보호

    /// <summary>
    ///   번역이 아니라 <b>환경값</b>인 키(글꼴 이름)를 사전에 없을 때만 채운다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>SLang</c> 은 없는 키에 <c>'[키]'</c> 를 돌려준다 — 화면 글자라면 눈에 띄어
    ///   좋지만, <b>글꼴 이름</b>에 그 값이 들어가면 <c>Font.Name := '[system.font]'</c> 가
    ///   되어 조용히 대체 글꼴로 그려진다. 화면은 멀쩡해 보이는데 잰 폭과 그린 폭이
    ///   어긋나 글자가 잘리는 식으로 <b>엉뚱한 곳에서</b> 문제가 터졌다.
    ///   .lang 파일이 값을 주면 그쪽이 이긴다 — 여기서는 <b>없을 때만</b> 채운다.
    /// </remarks>
    procedure ApplyBuiltinDefaults;
    /// <summary>기본 언어 파일을 아직 읽지 않았으면 한 번 읽는다.</summary>
    /// <remarks>
    ///   주의: 생성자는 <c>FLangCode</c> 를 'ko' 로 두면서 <b>아무것도 읽지 않았다</b>. 앱이
    ///   <see cref="ChangeLanguage"/> 를 부르지 않으면 "현재 언어는 ko" 라고 말하면서
    ///   사전은 비어 있는 상태가 되고, 그때 <c>SLang</c> 은 값 대신 <c>'[키]'</c> 를
    ///   돌려준다 — 화면에 키가 그대로 나온다.
    ///   주의: 놓치기 쉬웠던 이유: 화면 글자 대부분이 한글 리터럴이라 멀쩡해 보이고,
    ///     <c>SLang</c> 을 쓰는 <b>몇 곳만</b> 조용히 키를 드러낸다.
    ///   초기화 순서에 기대지 않도록 <b>첫 조회 시점</b>에 읽는다(클래스 생성자에서
    ///   읽으면 경로 제공자가 아직 준비되지 않았을 때 앱 시작이 통째로 무너진다).
    ///   파일이 없으면 <see cref="Change"/> 가 조용히 아무 일도 하지 않는다.
    /// </remarks>
    procedure EnsureLoaded;
    /// <summary>주소 캐시를 비운다. FLock 을 쥔 채 부른다.</summary>
    procedure InvalidateResCacheLocked;
    /// <summary>라이브러리가 등록한 내장 문구 가운데 그 언어의 것을 AInto 에 얹는다. 하나도 없으면 False.</summary>
    function LoadBuiltin(const ALangCode: string; AInto: TDictionary<string, string>; var ALangName: string): Boolean;
    /// <summary>언어 파일이 놓이는 폴더들 — 앱의 <c>data\lang</c>, 그다음 <see cref="AddFolder"/> 로 더한 것.</summary>
    function Folders: TArray<string>;
    /// <summary>그 언어의 파일들, 읽는 차례대로(뒤에 읽은 값이 이긴다).</summary>
    function FilesOf(const ALangCode: string): TArray<string>;
    /// <summary>없는 키를 추적 목록에 적는다(추적이 켜져 있을 때만).</summary>
    procedure RecordMissing(const AKey: string);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>전역 싱글턴 인스턴스.</summary>
    class property Instance: TLang read FInstance;

    /// <summary>언어 파일을 찾을 폴더를 더한다. 앱의 <c>data\lang</c> 다음에 읽어 여기의 값이 이긴다.</summary>
    /// <param name="AFolder"><c>data\lang</c> 과 같은 모양의 폴더(<c>&lt;코드&gt;.lang</c>, <c>&lt;코드&gt;\*.lang</c>). 아직 없어도 된다.</param>
    /// <remarks>
    ///   프로그램 폴더에 쓸 권한이 없는 사용자의 번역을 두는 자리다. 지금 언어는 다시 읽지 않는다 —
    ///   <see cref="Change"/> 앞에 부른다.
    /// </remarks>
    procedure AddFolder(const AFolder: string);
    /// <summary><see cref="AddFolder"/> 로 더한 폴더를 뺀다. 지금 언어는 다시 읽지 않는다.</summary>
    procedure RemoveFolder(const AFolder: string);
    /// <summary>한 언어의 문구를 지금 언어를 바꾸지 않고 AInto 에 읽는다(<see cref="Fallbacks"/> 는 넣지 않는다).</summary>
    /// <param name="AName">그 언어의 표시 이름(<c>@lang</c>). 어디에도 없으면 빈 문자열.</param>
    /// <param name="AExcept">읽지 않을 파일(전체 경로). 그 파일이 무엇을 덮는지 볼 때 쓴다.</param>
    /// <returns>내장 문구나 파일이 하나라도 있으면 True.</returns>
    function  ReadTexts(const ALangCode: string; AInto: TDictionary<string, string>; out AName: string;
      const AExcept: string = ''): Boolean;
    /// <summary>.lang 파일 하나를 읽어 AInto 에 얹는다. 잠금을 잡지 않는다 — 파일을 읽는 동안 조회가 서지 않게.</summary>
    class procedure ParseFile(const AFileName: string; AInto: TDictionary<string, string>;
      var ALangName: string); static;
    /// <summary>.lang 의 줄들을 AInto 에 얹는다.</summary>
    class procedure ParseLines(ALines: TStrings; AInto: TDictionary<string, string>; var ALangName: string); static;
    /// <summary>등록된 <c>resourcestring</c> 의 (키, 컴파일된 원문) 쌍. 순서는 정해져 있지 않다.</summary>
    function  ResStringTexts: TArray<TPair<string, string>>;
    /// <summary>
    ///   바꾼 언어에 없는 문구를 채울 언어 코드, 먼저 볼 것부터(기본 없음). 그 언어 자신과 이 목록에 든 언어로 바꿀 때는
    ///   쓰지 않는다. 이들에도 없는 <c>resourcestring</c> 은 컴파일된 원문이 나온다.
    /// </summary>
    property Fallbacks: TArray<string> read FFallbacks write FFallbacks;

    /// <summary>사용 가능한 언어 목록 (코드, 표시이름) 쌍 배열.</summary>
    function  Available: TArray<TPair<string, string>>;
    /// <summary>언어를 전환하고 옵저버에 알립니다(로드 실패 시 이전 상태 복원).</summary>
    procedure Change(const ALangCode: string);
    /// <summary>현재 언어 표시이름.</summary>
    function  CurrentName: string;
    /// <summary>현재 언어 코드.</summary>
    function  CurrentCode: string;
    /// <summary>현재 맵을 정렬된 .lang 파일로 내보냅니다.</summary>
    procedure ExportDefault(const AFileName: string);
    /// <summary>기본 언어(ko)로 초기화합니다.</summary>
    procedure Init;
    /// <summary>지정 키들을 window._lang 로 노출하는 JS 스니펫 생성.</summary>
    function  DictJs(const AKeys: array of string): string;
    /// <summary>내부 키-값 맵(읽기 전용 용도).</summary>
    function  Map: TDictionary<string, string>;
    /// <summary>라이브러리의 문구를 등록한다 — <see cref="RegisterLangText"/>.</summary>
    procedure RegisterText(const ALangCode: string; const AEmbedded: string);
    /// <summary>.lang 파일을 읽어 맵에 병합합니다.</summary>
    procedure LoadFile(const AFileName: string);
    /// <summary>언어 변경 옵저버 콜백 등록.</summary>
    /// <param name="ACallback">언어 변경 시 호출될 콜백.</param>
    /// <returns>해제에 사용할 구독 핸들. UnregisterObserver 에 전달합니다.</returns>
    function  RegisterObserver(ACallback: TProc): Integer;
    /// <summary>RegisterObserver 가 반환한 핸들의 옵저버를 해제합니다(콜백 비교 없이 핸들로 제거).</summary>
    /// <param name="AId">RegisterObserver 가 반환한 구독 핸들. 유효하지 않으면 무시.</param>
    procedure UnregisterObserver(AId: Integer);

    /// <summary>
    ///   한 유닛의 <c>resourcestring</c> 등록표를 채웁니다. 키는 <c>AUnitName.AItems[i].Name</c> 로 조립되어
    ///   저장되며, 이후 그 주소로 <see cref="ResolveResString"/> 호출 시 이 키로 <c>.lang</c> 맵을 조회합니다.
    /// </summary>
    /// <param name="AUnitName">등록 유닛명(키 접두어). 보통 생성기가 소스 파일명에서 뽑는다.</param>
    /// <param name="AItems">그 유닛의 resourcestring 주소·식별자 쌍 목록.</param>
    /// <remarks>동일 주소를 다시 등록하면 이전 키를 덮어씁니다(재실행에 안전).</remarks>
    procedure RegisterResStrings(const AUnitName: string; const AItems: array of TResStringItem);
    /// <summary>
    ///   <see cref="RegisterResStrings"/> 로 등록한 주소들을 표에서 제거합니다. 등록 유닛이
    ///   담긴 BPL 이 언로드될 때(<c>UnloadPackage</c>) 반드시 호출해야 합니다.
    /// </summary>
    /// <param name="AItems">등록 때 넘긴 것과 같은 목록.</param>
    /// <remarks>
    ///   표의 키가 <c>PResStringRec</c> 주소 자체라, 언로드된 모듈의 항목이 남아 있으면
    ///   나중에 같은 주소에 매핑된 다른 모듈의 <c>resourcestring</c> 이 엉뚱한 키로 해석됩니다.
    ///   등록되지 않은 항목이 섞여 있어도 무시하므로 중복 호출은 안전합니다.
    /// </remarks>
    procedure UnregisterResStrings(const AItems: array of TResStringItem);

    /// <summary>키의 지역화 문자열. 없으면 '[key]'.</summary>
    function  Localize(const AKey: string): string; overload;
    /// <summary>지역화 문자열을 args 로 서식화(Format).</summary>
    function  Localize(const AKey: string; const AArgs: array of const): string; overload;
    /// <summary>키의 지역화 문자열. 없으면 ADefault.</summary>
    function  LocalizeDef(const AKey, ADefault: string): string; overload;
    /// <summary>지역화(없으면 ADefault)를 args 로 서식화.</summary>
    function  LocalizeDef(const AKey, ADefault: string; const AArgs: array of const): string; overload;

    /// <summary>
    ///   등록된 <c>resourcestring</c> 주소를 현재 언어로 해석합니다. 해석 우선순위는
    ///   ①등록된 키의 <c>.lang</c> 값 → ②(미등록이거나 <c>.lang</c> 에 없으면) 컴파일된 원문(<c>LoadResString</c>).
    /// </summary>
    /// <param name="ARes"><c>@리소스문자열</c> 로 얻은 주소.</param>
    /// <returns>번역문 또는(폴백 시) 컴파일된 한국어 원문.</returns>
    /// <remarks>
    ///   미등록 주소는 조용히 <c>LoadResString</c> 로 폴백한다(생성기 미실행 상태에서도 무회귀).
    ///   등록됐지만 <c>.lang</c> 에 값이 없는 경우는 폴백하되, 미싱키 추적이 켜져 있으면
    ///   <see cref="SetTrackMissingKeys"/> 대상에 기록한다 — 부분 번역은 정상 동작, 전수 검증은 이 추적으로 한다.
    /// </remarks>
    function  ResolveResString(ARes: PResStringRec): string;

    /// <summary>키 존재 여부.</summary>
    function  HasKey(const AKey: string): Boolean;
    /// <summary>미싱(미번역) 키 수집 on/off. 켜면 없는 키 참조 시 기록. 기본 꺼짐.</summary>
    procedure SetTrackMissingKeys(AEnabled: Boolean);
    /// <summary>수집된 미싱 키(정렬).</summary>
    function  MissingKeys: TArray<string>;
    /// <summary>수집된 미싱 키를 'key=' 형태로 파일 내보내기(.lang 시드).</summary>
    procedure ExportMissingKeys(const AFileName: string);
  end;

{$REGION 'backward-compat free functions (TLang.Instance 위임)'}
/// <summary>언어 파일과 언어별 폴더에서 찾은 (코드, 표시 이름) 쌍을 코드순으로 반환한다.</summary>
function AvailableLanguages: TArray<TPair<string, string>>;
/// <summary>앱 설정의 언어 값을 실제 언어 코드로 푼다.</summary>
/// <param name="ASetting">설정 값 — <c>auto</c>(또는 빈 값)·<c>ko</c>·<c>en</c>·<c>qps</c> 등.</param>
/// <returns><c>auto</c> 면 Windows 표시 언어가 한국어일 때 <c>ko</c>, 아니면 <c>en</c>. 그 밖의 값은 소문자로 그대로.</returns>
function ResolveLanguage(const ASetting: string): string;
/// <summary>지정 언어의 .lang 파일을 읽어 번역 사전을 교체하고, 성공하면 옵저버에 알린다.</summary>
/// <remarks>주의: 해당 파일이 없거나 읽은 번역 사전이 비어 있으면 이전 언어가 유지된다.</remarks>
procedure ChangeLanguage(const ALangCode: string);
/// <summary>현재 언어의 표시 이름을 반환한다. 초기값은 <c>ko</c>이며 <c>@lang</c> 지시자로 갱신된다.</summary>
function CurrentLang: string;
/// <summary>현재 적용된 언어 코드를 반환한다. 초기값은 <c>ko</c>다.</summary>
function CurrentLangCode: string;
/// <summary>현재 번역 사전을 키순으로 정렬해 UTF-8 .lang 파일로 저장한다.</summary>
/// <remarks>주의: 내보낸 파일의 <c>@lang=ko</c> 헤더는 현재 언어와 관계없이 고정된다.</remarks>
procedure ExportDefaultLang(const AFileName: string);
/// <summary>기본 언어 <c>ko</c>의 .lang 파일로 언어 전환을 시도한다.</summary>
procedure InitLang;
/// <summary>지정한 키의 지역화 문자열을 <c>window._lang</c>에 담고 <c>window.SLang</c> 조회 함수를 정의하는 JS 스니펫을 반환한다.</summary>
function LangDictJs(const AKeys: array of string): string;
/// <summary>현재 번역 사전의 내부 인스턴스를 읽기 전용 용도로 반환한다.</summary>
function LangMap: TDictionary<string, string>;
/// <summary>.lang 파일의 비어 있지 않은 번역값을 현재 사전에 병합하고 <c>@lang</c> 지시자로 표시 이름을 갱신한다.</summary>
procedure LoadLangFile(const AFileName: string);
/// <summary>
///   라이브러리가 자기 문구(.lang 파일의 내용, <c>$embedstr</c> 로 넣은 것)를 등록한다. 앱이 언어 파일을 두지
///   않아도 컨트롤의 문구가 나오고, 앱의 <c>data\lang</c> 이 있으면 그 값이 이긴다.
/// </summary>
procedure RegisterLangText(const ALangCode: string; const AEmbedded: string);
/// <summary>언어 전환에 성공할 때 호출할 콜백을 등록한다.</summary>
/// <returns><see cref="UnregisterLanguageObserver"/>에 전달할 구독 핸들.</returns>
function RegisterLanguageObserver(ACallback: TProc): Integer;
/// <summary>구독 핸들로 콜백 등록을 해제한다. 등록되지 않은 핸들은 무시한다.</summary>
procedure UnregisterLanguageObserver(AId: Integer);
/// <summary>키의 지역화 문자열을 반환한다. 키가 없으면 <c>[키]</c>를 반환한다.</summary>
function SLang(const AKey: string): string; overload;
/// <summary>지역화 문자열이나 <c>[키]</c>에 서식 인자를 적용한다. 서식 오류 시 적용 전 문자열을 반환한다.</summary>
function SLang(const AKey: string; const AArgs: array of const): string; overload;
/// <summary>키의 지역화 문자열을 반환한다. 키가 없으면 <c>ADefault</c>를 반환한다.</summary>
function SLangDef(const AKey, ADefault: string): string; overload;
/// <summary>지역화 문자열이나 <c>ADefault</c>에 서식 인자를 적용한다. 서식 오류 시 적용 전 문자열을 반환한다.</summary>
function SLangDef(const AKey, ADefault: string; const AArgs: array of const): string; overload;
/// <summary>현재 번역 사전에 지정한 키가 있는지 반환한다.</summary>
function HasLangKey(const AKey: string): Boolean;
/// <summary><c>SLang</c>과 등록된 <c>resourcestring</c> 조회에서 번역이 빠진 키를 수집할지 설정한다.</summary>
/// <remarks>수집을 꺼도 이미 기록된 키는 남는다.</remarks>
procedure SetTrackMissingKeys(AEnabled: Boolean);
/// <summary>수집된 미번역 키를 중복 없이 정렬해 반환한다.</summary>
function MissingLangKeys: TArray<string>;
/// <summary>수집된 미번역 키를 키순으로 정렬해 각 줄에 <c>key=</c> 형태로 UTF-8 파일에 저장한다.</summary>
procedure ExportMissingKeys(const AFileName: string);
{$ENDREGION}

{$REGION 'resourcestring 브리지 (SRes / RegisterLangStrings)'}
/// <summary>
///   유닛 하나의 <c>resourcestring</c> 등록표를 채운다(<see cref="TLang.RegisterResStrings"/> 위임).
///   생성기가 각 유닛 초기화부(주로 <c>initialization</c>)에서 호출하도록 만든다.
/// </summary>
/// <param name="AUnitName">등록 유닛명. 최종 키 접두어(<c>유닛명.식별자</c>)로 쓰인다.</param>
/// <param name="AItems">그 유닛의 resourcestring 주소·식별자 쌍 목록.</param>
procedure RegisterLangStrings(const AUnitName: string; const AItems: array of TResStringItem);
/// <summary>
///   등록표에서 해당 주소들을 지운다(<see cref="TLang.UnregisterResStrings"/> 위임).
///   생성기가 각 등록 유닛의 <c>finalization</c> 에서 호출하도록 만든다 — BPL 이 언로드된
///   뒤에도 항목이 남아 있으면 같은 주소에 매핑되는 다른 모듈의 문자열이 엉뚱한 키로 해석된다.
/// </summary>
/// <param name="AItems">등록 때 넘긴 것과 같은 목록.</param>
procedure UnregisterLangStrings(const AItems: array of TResStringItem);

/// <summary>
///   <c>resourcestring</c> 을 현재 언어로 해석한다.
///   <c>resourcestring</c> 자체는 컴파일 타임 리소스라 런타임에 못 바꾸므로, 주소로 키를 찾아
///   <see cref="SLang"/> 과 같은 저장소(<see cref="TLang"/>)에 묻는 우회가 필요하다
///   (DevExpress 의 <c>cxGetResourceString</c> 과 같은 구조). RTL 자신도 <c>LoadResString(@SW10VersionStr)</c>
///   처럼 <c>PResStringRec</c> 를 표준으로 쓴다.
/// </summary>
/// <param name="ARes"><c>@SFileNotFound</c> 처럼 resourcestring 앞에 <c>@</c> 를 붙여 얻는 주소.</param>
/// <returns>등록된 키의 번역문. 미등록 주소이거나 번역이 없으면 컴파일된 원문(<c>LoadResString</c>).</returns>
/// <remarks>
///   사용 예: <c>raise EFileError.Create(SRes(@SFileNotFound, [AFileName]));</c>
/// </remarks>
function SRes(ARes: PResStringRec): string; overload;
/// <summary><c>Format(SRes(ARes), AArgs)</c> 대신 쓰는 서식 인자 오버로드. 서식 오류 시 서식화 전 원문을 반환한다.</summary>
/// <param name="ARes">resourcestring 주소.</param>
/// <param name="AArgs">Format 서식 인자.</param>
/// <returns>서식화된 번역문(또는 폴백 원문).</returns>
function SRes(ARes: PResStringRec; const AArgs: array of const): string; overload;
{$ENDREGION}

implementation

{$REGION 'uses'}
uses
  System.AppInfo,
  System.EncodingDetect;
{$ENDREGION}

{ 언어 파일 폴더(<c>data\lang</c>).
  실행 파일 옆만 본다 — 라이브러리 자신의 문구는 코드 안에 있다(<see cref="RegisterLangText"/>). }
function LangRoot: string;
begin
  { what the application ships: <exe>\data\lang }
  Result := TPath.Combine(TAppInfo.Paths.Resources, 'lang');
end;

{$REGION 'TLang'}
class constructor TLang.Create;
begin
  FInstance := TLang.Create;
end;

class destructor TLang.Destroy;
begin
  { FreeAndNil — 종료 순서상 이 뒤에 Instance 를 만지는 코드가 있을 수 있다
    (등록 유닛의 finalization). nil 로 두면 그쪽에서 Assigned 로 걸러낼 수 있다. }
  FreeAndNil(FInstance);
end;

constructor TLang.Create;
begin
  inherited Create;
  FLangCode := 'ko';
  FLangName := 'ko';
  FLock := TObject.Create;
  FMap := TDictionary<string, string>.Create;
  FObserverSeq := 0;
  FObservers := TDictionary<Integer, TProc>.Create;
  FResMap := TDictionary<PResStringRec, string>.Create;
  FResCache := TDictionary<PResStringRec, string>.Create;
  FTrackMissing := False;
  FMissingKeys := nil;   // SetTrackMissingKeys(True) 시 지연 생성

  { 파일이 아예 없어도 글꼴 키는 답을 갖고 있어야 한다 }
  ApplyBuiltinDefaults;
end;

procedure TLang.ApplyBuiltinDefaults;

  procedure Put(const AKey, AValue: string);
  begin
    if (AValue <> '') and not FMap.ContainsKey(AKey) then
    begin
      FMap.Add(AKey, AValue);
    end;
  end;

begin
  { UI 글꼴은 OS 가 이미 정해 두었다 — 한국어 Windows 면 맑은 고딕, 영어면 Segoe UI.
    번역 파일에 적어 두는 것보다 이쪽이 정확하다. }
  var LFont: string := OsMessageFontName;

  if LFont = '' then
  begin
    LFont := 'Segoe UI';
  end;

  Put('system.font', LFont);
  Put('system.font.mono', 'Consolas');
end;

destructor TLang.Destroy;
begin
  { FObservers 는 TDictionary<Integer, TProc> — TProc 는 IInterface 형식 anonymous method.
    RefCount 해제 시 captured object 가 stale 이면 cascade. try/except 로 swallow. }
  try
    if FObservers <> nil then
    begin
      try
        FObservers.Clear;
      except
      end;
    end;

    FObservers.Free;
  except
  end;

  try
    FMap.Free;
  except
  end;

  try
    FResMap.Free;
  except
  end;

  try
    FResCache.Free;
  except
  end;

  try
    FMissingKeys.Free;   // nil 이면 무해
  except
  end;

  FLock.Free;

  inherited;
end;

function TLang.Folders: TArray<string>;
begin
  System.TMonitor.Enter(FLock);
  try
    Result := [LangRoot] + FFolders;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

procedure TLang.AddFolder(const AFolder: string);
begin
  System.TMonitor.Enter(FLock);
  try
    for var LFolder in FFolders do
    begin
      if SameText(LFolder, AFolder) then
      begin
        Exit;
      end;
    end;

    FFolders := FFolders + [AFolder];
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

procedure TLang.RemoveFolder(const AFolder: string);
begin
  System.TMonitor.Enter(FLock);
  try
    for var I := High(FFolders) downto 0 do
    begin
      if SameText(FFolders[I], AFolder) then
      begin
        Delete(FFolders, I, 1);
      end;
    end;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

{ 한 언어의 폴더 안 파일들을 읽는 차례로 놓는다 — 이름 차례, <코드>.lang 은 맨 뒤(그 폴더의 다른 파일을 이긴다). }
procedure SortLanguageFiles(var AFiles: TArray<string>; const ALangCode: string);
begin
  TArray.Sort<string>(AFiles);

  for var I := 0 to High(AFiles) do
  begin
    if SameText(TPath.GetFileName(AFiles[I]), ALangCode + '.lang') then
    begin
      var LOwn := AFiles[I];
      Delete(AFiles, I, 1);
      AFiles := AFiles + [LOwn];
      Exit;
    end;
  end;
end;

function TLang.FilesOf(const ALangCode: string): TArray<string>;
begin
  Result := nil;

  { 주의: <b>한 언어 = 파일 여럿</b>. 키 조회(A 경로)·등록 문자열(B 경로)·앱 자신의 번역이 따로
    배포되므로 <c>data\lang\&lt;코드&gt;\*.lang</c> 을 모두 읽는다. 한 파일(<c>&lt;코드&gt;.lang</c>)도 읽는다 —
    그 자리에 파일을 두는 앱이 아직 있다. 키가 겹치면 <b>뒤에 읽은 것</b>이 이긴다. }
  for var LRoot in Folders do
  begin
    var LSingle := TPath.Combine(LRoot, ALangCode + '.lang');
    if TFile.Exists(LSingle) then
    begin
      Result := Result + [LSingle];
    end;

    var LDir := TPath.Combine(LRoot, ALangCode);
    if TDirectory.Exists(LDir) then
    begin
      var LInDir := TDirectory.GetFiles(LDir, '*.lang');
      SortLanguageFiles(LInDir, ALangCode);
      Result := Result + LInDir;
    end;
  end;
end;

function TLang.ReadTexts(const ALangCode: string; AInto: TDictionary<string, string>; out AName: string;
  const AExcept: string): Boolean;
begin
  AName := '';
  Result := LoadBuiltin(ALangCode, AInto, AName);

  for var LFile in FilesOf(ALangCode) do
  begin
    if SameText(LFile, AExcept) then
    begin
      Continue;
    end;

    ParseFile(LFile, AInto, AName);
    Result := True;
  end;
end;

function TLang.ResStringTexts: TArray<TPair<string, string>>;
begin
  System.TMonitor.Enter(FLock);
  try
    SetLength(Result, FResMap.Count);
    var LCount := 0;
    for var LPair in FResMap do
    begin
      Result[LCount] := TPair<string, string>.Create(LPair.Value, LoadResString(LPair.Key));
      Inc(LCount);
    end;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TLang.Available: TArray<TPair<string, string>>;

  { 머리(주석·지시자)에서 @lang= 을 찾는다. 첫 키 줄을 만나면 멈춘다 — 수만 줄짜리 파일을 끝까지 읽지 않게. }
  function ReadLangName(const AFile: string): string;
  begin
    Result := '';
    var LReader := TStreamReader.Create(AFile, TEncoding.UTF8, True);
    try
      while not LReader.EndOfStream do
      begin
        var LLine := Trim(LReader.ReadLine);
        if (LLine = '') or (LLine[1] = '#') or (LLine[1] = ';') then
        begin
          Continue;
        end;

        if LLine.StartsWith('@lang=') then
        begin
          Result := Trim(Copy(LLine, 7, MaxInt));
          Exit;
        end;

        if LLine[1] <> '@' then
        begin
          Exit;
        end;
      end;
    finally
      LReader.Free;
    end;
  end;

  { 이름은 뒤 폴더의 것이 이긴다(문구와 같다). 이름이 없는 파일은 앞의 이름을 지우지 않는다. }
  procedure Note(ANames: TDictionary<string, string>; const ACode, AName: string);
  begin
    if AName <> '' then
    begin
      ANames.AddOrSetValue(ACode, AName);
    end
    else
    begin
      ANames.TryAdd(ACode, '');
    end;
  end;

begin
  { 주의: 언어는 두 모양으로 놓인다 — 한 파일(<코드>.lang)과 한 언어 = 파일 여럿인 폴더(<코드>\).
    Change 가 둘 다 읽으므로 목록도 둘 다 세야 한다. 폴더만 쓰는 앱에서 한 층만 훑으면 목록이 0개가 되어
    언어 선택 UI 가 통째로 사라진다. 같은 코드가 둘 다 있으면 하나로 친다(파일 시스템처럼 대소문자 무시). }
  var LNames := TDictionary<string, string>.Create(TIStringComparer.Ordinal);
  try
    for var LRoot in Folders do
    begin
      if not TDirectory.Exists(LRoot) then
      begin
        Continue;
      end;

      for var LFile in TDirectory.GetFiles(LRoot, '*.lang') do
      begin
        Note(LNames, TPath.GetFileNameWithoutExtension(LFile), ReadLangName(LFile));
      end;

      for var LDir in TDirectory.GetDirectories(LRoot) do
      begin
        var LInDir := TDirectory.GetFiles(LDir, '*.lang');
        if Length(LInDir) = 0 then
        begin
          Continue;
        end;

        var LCode := TPath.GetFileName(LDir);
        SortLanguageFiles(LInDir, LCode);
        for var LFile in LInDir do
        begin
          Note(LNames, LCode, ReadLangName(LFile));
        end;
      end;
    end;

    var LCodes := LNames.Keys.ToArray;
    TArray.Sort<string>(LCodes);
    SetLength(Result, Length(LCodes));
    for var I := 0 to High(LCodes) do
    begin
      var LName := LNames[LCodes[I]];
      if LName = '' then
      begin
        LName := LCodes[I];
      end;

      Result[I] := TPair<string, string>.Create(LCodes[I], LName);
    end;
  finally
    LNames.Free;
  end;
end;

procedure TLang.EnsureLoaded;
begin
  // 조회마다 오는 길이다 — 이미 읽었으면 잠금 없이 돌아간다.
  if FAutoLoaded then
  begin
    Exit;
  end;

  System.TMonitor.Enter(FLock);
  try
    if FAutoLoaded then
    begin
      Exit;
    end;

    { 주의: Change 를 부르기 <b>전에</b> 표시한다 — Change 가 옵저버를 깨우고 그 옵저버가
      다시 조회하면 여기로 되돌아온다. 실패해도 다시 시도하지 않는다(조회할 때마다
      없는 파일을 찾는 일이 없도록). }
    FAutoLoaded := True;
  finally
    System.TMonitor.Exit(FLock);
  end;

  Change(FLangCode);
end;

procedure TLang.Change(const ALangCode: string);
begin
  { 명시적으로 언어를 정했으면 자동 로드는 할 일이 없다. 파일이 없어 아래에서 돌아가도
    마찬가지다 — 앱이 고른 언어를 못 읽는 상황에서 기본 언어를 몰래 끼워 넣지 않는다. }
  FAutoLoaded := True;

  var LFiles := FilesOf(ALangCode);

  { 주의: 파일은 <b>잠금 밖에서</b> 새 사전으로 읽는다. 읽다가 실패하거나 비어 있으면 지금 상태에
    손대지 않고 돌아가면 되고, 읽는 동안 다른 스레드의 조회도 서지 않는다. }
  var LNew := TDictionary<string, string>.Create;
  var LNewName := '';
  var LSnapshot: TArray<TProc>;
  try
    { 라이브러리의 문구가 바닥, 앱의 파일이 그 위다. 그 언어의 내장 문구가 없으면 파일이 있을 때만 영어를 깐다
      (파일도 내장 문구도 없는 언어로는 바꾸지 않는다). }
    var LIgnored := '';
    var LHasBuiltin := LoadBuiltin(ALangCode, LNew, LNewName);
    if not LHasBuiltin and (Length(LFiles) > 0) then
    begin
      LoadBuiltin('en', LNew, LIgnored);
    end;

    { 앱이 정한 언어들(Fallbacks)을 뒤의 것부터 깐다 — 먼저 볼 언어가 위로 온다. 그 위에 이 언어 자신의 것을 다시 얹는다. }
    var LFallbacks := FFallbacks;
    if (LHasBuiltin or (Length(LFiles) > 0)) and not TArray.Contains<string>(LFallbacks, ALangCode) then
    begin
      for var I := High(LFallbacks) downto 0 do
      begin
        ReadTexts(LFallbacks[I], LNew, LIgnored);
      end;

      if LHasBuiltin and (Length(LFallbacks) > 0) then
      begin
        LoadBuiltin(ALangCode, LNew, LIgnored);
      end;
    end;

    for var LFile in LFiles do
    begin
      ParseFile(LFile, LNew, LNewName);
    end;

    if LNew.Count = 0 then
    begin
      Exit;
    end;

    System.TMonitor.Enter(FLock);
    try
      FReadLock.BeginWrite;
      try
        { 주의: FMap 객체는 바꾸지 않고 내용만 갈아 끼운다 — <c>Map</c> 으로 받아 간 쪽이 같은 객체를 쥐고 있다. }
        FMap.Clear;
        for var LPair in LNew do
        begin
          FMap.Add(LPair.Key, LPair.Value);
        end;

        FLangCode := ALangCode;
        { 이름(@lang)이 없는 언어는 코드로 부른다 — 앞 언어의 이름이 남지 않게 }
        FLangName := if LNewName <> '' then LNewName else ALangCode;

        { 주의: FMap.Clear 로 내장 기본값도 함께 날아갔다 — 다시 얹는다(파일 값이 있으면 그대로 둔다) }
        ApplyBuiltinDefaults;
        FResCache.Clear;
      finally
        FReadLock.EndWrite;
      end;

      { 성공 — 락 안에서 옵저버 스냅샷 복사 }
      LSnapshot := FObservers.Values.ToArray;
    finally
      System.TMonitor.Exit(FLock);
    end;
  finally
    LNew.Free;
  end;

  { 옵저버 알림 — 락 밖에서 호출(콜백-내-외부락 데드락 회피) }
  for var LCb in LSnapshot do
    LCb();
end;

function TLang.CurrentName: string;
begin
  Result := FLangName;
end;

function TLang.CurrentCode: string;
begin
  Result := FLangCode;
end;

procedure TLang.ExportDefault(const AFileName: string);
begin
  { FMap 스냅샷은 락 안에서만 뜨고, 파일 IO는 락 밖에서 수행 —
    Change 의 FMap.Clear/스왑과 경합해도 freed 딕셔너리를 순회하지 않도록 보호 }
  var LKeys: TArray<string>;
  var LSnapshot := TDictionary<string, string>.Create;
  try
    System.TMonitor.Enter(FLock);
    try
      LKeys := FMap.Keys.ToArray;
      TArray.Sort<string>(LKeys);
      LSnapshot.Clear;

      for var LKey in FMap.Keys do
        LSnapshot.Add(LKey, FMap[LKey]);
    finally
      System.TMonitor.Exit(FLock);
    end;

    var LSL := TStringList.Create;
    try
      LSL.Add('# Language file');
      LSL.Add('# Generated: ' + DateToStr(Now));
      LSL.Add('@lang=ko');
      LSL.Add('');

      for var I := 0 to High(LKeys) do
      begin
        var LKey := LKeys[I];
        LSL.Add(LKey + '=' + StringReplace(LSnapshot[LKey], sLineBreak, '\n', [rfReplaceAll]));
      end;

      LSL.SaveToFile(AFileName, TEncoding.UTF8);
    finally
      LSL.Free;
    end;
  finally
    LSnapshot.Free;
  end;
end;

procedure TLang.Init;
begin
  { 기본값 ko — DPR에서 설정된 언어 코드로 호출 }
  Change('ko');
end;

function TLang.DictJs(const AKeys: array of string): string;
begin
  var LSB := TStringBuilder.Create(512);
  try
    LSB.Append('(function(){window._lang={');
    for var I := 0 to High(AKeys) do
    begin
      if I > 0 then
        LSB.Append(',');

      { JS 문자열 리터럴 이스케이프 — 단일 패스 }
      var LVal := TEncodingDetector.JsStringEscape(Localize(AKeys[I]));
      LSB.Append('''').Append(AKeys[I]).Append(''':''').Append(LVal).Append('''');
    end;

    LSB.Append('};');
    LSB.Append('window.SLang=function(k){return window._lang[k]||(''[''+k+'']'');};');
    LSB.Append('})()');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function TLang.Map: TDictionary<string, string>;
begin
  System.TMonitor.Enter(FLock);
  try
    Result := FMap;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

procedure TLang.InvalidateResCacheLocked;
begin
  FReadLock.BeginWrite;
  try
    FResCache.Clear;
  finally
    FReadLock.EndWrite;
  end;
end;

procedure TLang.LoadFile(const AFileName: string);
begin
  { 먼저 바닥을 깐다 — 나중에 자동으로 읽으면 여기서 얹은 값이 지워진다 }
  EnsureLoaded;

  var LRead := TDictionary<string, string>.Create;
  try
    var LName := '';
    ParseFile(AFileName, LRead, LName);

    System.TMonitor.Enter(FLock);
    try
      FReadLock.BeginWrite;
      try
        for var LPair in LRead do
        begin
          FMap.AddOrSetValue(LPair.Key, LPair.Value);
        end;

        if LName <> '' then
        begin
          FLangName := LName;
        end;

        FResCache.Clear;
      finally
        FReadLock.EndWrite;
      end;
    finally
      System.TMonitor.Exit(FLock);
    end;
  finally
    LRead.Free;
  end;
end;

class procedure TLang.ParseFile(const AFileName: string; AInto: TDictionary<string, string>;
  var ALangName: string);
begin
  if not FileExists(AFileName) then
    Exit;

  var LSL := TStringList.Create;
  try
    LSL.LoadFromFile(AFileName, TEncoding.UTF8);
    ParseLines(LSL, AInto, ALangName);
  finally
    LSL.Free;
  end;
end;

procedure TLang.RegisterText(const ALangCode: string; const AEmbedded: string);
begin
  { $embedstr 의 상수는 글자 하나가 파일의 바이트 하나다 }
  var LBytes: TBytes;
  SetLength(LBytes, Length(AEmbedded));
  for var I := 1 to Length(AEmbedded) do
  begin
    LBytes[I - 1] := Byte(Ord(AEmbedded[I]));
  end;

  var LBuiltin: TBuiltinLang;
  LBuiltin.Code := ALangCode;
  { 등록한 유닛의 상수다: 그 패키지가 내려간 뒤에도 남으므로 제 사본을 쥔다 }
  UniqueString(LBuiltin.Code);
  LBuiltin.Text := TEncoding.UTF8.GetString(LBytes);
  if (LBuiltin.Text <> '') and (LBuiltin.Text[1] = #$FEFF) then
  begin
    Delete(LBuiltin.Text, 1, 1);
  end;

  System.TMonitor.Enter(FLock);
  try
    FBuiltins := FBuiltins + [LBuiltin];
  finally
    System.TMonitor.Exit(FLock);
  end;

  if not FAutoLoaded then
  begin
    Exit;
  end;

  { 이미 읽은 뒤에 온 패키지 — 빠진 키만 채운다(앱이 얹은 값은 그대로) }
  var LNew := TDictionary<string, string>.Create;
  try
    var LIgnored := '';
    if not LoadBuiltin(FLangCode, LNew, LIgnored) then
    begin
      LoadBuiltin('en', LNew, LIgnored);
    end;

    System.TMonitor.Enter(FLock);
    try
      FReadLock.BeginWrite;
      try
        for var LPair in LNew do
        begin
          FMap.TryAdd(LPair.Key, LPair.Value);
        end;
        FResCache.Clear;
      finally
        FReadLock.EndWrite;
      end;
    finally
      System.TMonitor.Exit(FLock);
    end;
  finally
    LNew.Free;
  end;
end;

function TLang.LoadBuiltin(const ALangCode: string; AInto: TDictionary<string, string>; var ALangName: string): Boolean;
begin
  Result := False;

  System.TMonitor.Enter(FLock);
  var LBuiltins := FBuiltins;
  System.TMonitor.Exit(FLock);

  for var LBuiltin in LBuiltins do
  begin
    if not SameText(LBuiltin.Code, ALangCode) then
    begin
      Continue;
    end;

    var LSL := TStringList.Create;
    try
      LSL.Text := LBuiltin.Text;
      ParseLines(LSL, AInto, ALangName);
      Result := True;
    finally
      LSL.Free;
    end;
  end;
end;

class procedure TLang.ParseLines(ALines: TStrings; AInto: TDictionary<string, string>; var ALangName: string);
begin
  for var I := 0 to ALines.Count - 1 do
  begin
    { 값의 후행 공백은 살려야 한다 — 연결용 접두사('오류: ' 등)가 실제로 있다.
      그래서 Trim 이 아니라 TrimLeft 로 좌측만 정리한다. }
    var LLine := TrimLeft(ALines[I]);

    { 빈 줄, 주석 건너뛰기 }
    if (LLine = '') or (LLine[1] = '#') or (LLine[1] = ';') then
      Continue;

    { @lang 지시자 }
    if Copy(LLine, 1, 6) = '@lang=' then
    begin
      ALangName := Trim(Copy(LLine, 7, MaxInt));
      Continue;
    end;

    { key=value }
    var LPos := Pos('=', LLine);
    if LPos > 1 then
    begin
      var LKey := Trim(Copy(LLine, 1, LPos - 1));
      var LValue := Copy(LLine, LPos + 1, MaxInt);
      { \n 이스케이프 처리 }
      LValue := StringReplace(LValue, '\n', sLineBreak, [rfReplaceAll]);

      { 주의: 빈 값은 '미번역'이다 — 맵에 넣지 않는다. 넣으면 SRes/SLang 이 빈
        문자열을 그대로 돌려줘 메시지가 통째로 사라진다(부분 번역 파일은
        키만 있고 값이 빈 것이 정상 상태이므로 실제로 자주 발생한다).
        건너뛰면 폴백 경로를 타서 원문이 나오고 미싱키 추적에도 잡힌다. }
      if LValue <> '' then
      begin
        AInto.AddOrSetValue(LKey, LValue);
      end;
    end;
  end;
end;

procedure TLang.RecordMissing(const AKey: string);
begin
  System.TMonitor.Enter(FLock);
  try
    if FTrackMissing and (FMissingKeys <> nil) then
    begin
      FMissingKeys.AddOrSetValue(AKey, True);
    end;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TLang.RegisterObserver(ACallback: TProc): Integer;
begin
  System.TMonitor.Enter(FLock);
  try
    Inc(FObserverSeq);
    Result := FObserverSeq;
    FObservers.Add(Result, ACallback);
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

procedure TLang.UnregisterObserver(AId: Integer);
begin
  System.TMonitor.Enter(FLock);
  try
    { 콜백 값 비교 없이 핸들로 제거 — 없는 핸들이면 무해 }
    FObservers.Remove(AId);
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

procedure TLang.RegisterResStrings(const AUnitName: string; const AItems: array of TResStringItem);
begin
  System.TMonitor.Enter(FLock);
  try
    for var LItem in AItems do
    begin
      { 빈 칸(표보다 적게 채운 목록)은 문구가 아니다 — 원문을 읽는 쪽(ResStringTexts)이 nil 을 읽게 된다 }
      if LItem.Res = nil then
      begin
        Continue;
      end;

      { 재등록(재실행) 시 이전 키를 덮어쓴다 — 생성기를 여러 번 돌려도 안전 }
      FResMap.AddOrSetValue(LItem.Res, AUnitName + '.' + LItem.Name);
    end;

    InvalidateResCacheLocked;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

procedure TLang.UnregisterResStrings(const AItems: array of TResStringItem);
begin
  System.TMonitor.Enter(FLock);
  try
    for var LItem in AItems do
    begin
      FResMap.Remove(LItem.Res);
    end;

    { 주의: 캐시도 주소가 키다 — 언로드된 모듈의 항목이 남으면 같은 주소에 올라온 다른 모듈의 글자로 답한다. }
    InvalidateResCacheLocked;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TLang.Localize(const AKey: string): string;
begin
  EnsureLoaded;

  var LFound: Boolean;
  FReadLock.BeginRead;
  try
    LFound := FMap.TryGetValue(AKey, Result);
  finally
    FReadLock.EndRead;
  end;

  if not LFound then
  begin
    Result := '[' + AKey + ']';

    if FTrackMissing then
    begin
      RecordMissing(AKey);
    end;
  end;
end;

function TLang.Localize(const AKey: string; const AArgs: array of const): string;
begin
  { 번역문에 잘못된/여분의 % 서식지정자가 있으면 Format 이 EConvertError 를 던진다.
    실패 시 서식화 전 원문을 반환해 예외가 UI 로 전파되지 않게 한다. }
  var LText := Localize(AKey);
  try
    Result := Format(LText, AArgs);
  except
    on E: Exception do
    begin
      Result := LText;
    end;
  end;
end;

function TLang.LocalizeDef(const AKey, ADefault: string): string;
begin
  EnsureLoaded;

  var LFound: Boolean;
  FReadLock.BeginRead;
  try
    LFound := FMap.TryGetValue(AKey, Result);
  finally
    FReadLock.EndRead;
  end;

  if not LFound then
    Result := ADefault;
end;

function TLang.LocalizeDef(const AKey, ADefault: string; const AArgs: array of const): string;
begin
  { 번역문에 잘못된/여분의 % 서식지정자가 있으면 Format 이 예외를 던진다.
    실패 시 서식화 전 원문을 반환한다. }
  var LText := LocalizeDef(AKey, ADefault);
  try
    Result := Format(LText, AArgs);
  except
    on E: Exception do
    begin
      Result := LText;
    end;
  end;
end;

function TLang.ResolveResString(ARes: PResStringRec): string;
begin
  { 0) 같은 주소를 이미 풀어 둔 적이 있으면 그 글자를 바로 준다 — 읽기 잠금 하나와 주소 조회 한 번이다. }
  var LCached: Boolean;
  FReadLock.BeginRead;
  try
    LCached := FResCache.TryGetValue(ARes, Result);
  finally
    FReadLock.EndRead;
  end;

  if LCached then
  begin
    Exit;
  end;

  { 1) 주소로 등록된 키를 찾는다. 미등록 주소(생성기 미실행, 또는 방금 추가한 신규
    resourcestring)는 조용히 컴파일된 원문(LoadResString)으로 폴백한다 — 이게
    전환을 어느 시점에 멈춰도 앱이 깨지지 않게 하는 무회귀 보장이다. }
  var LKey: string;
  var LRegistered: Boolean;

  System.TMonitor.Enter(FLock);
  try
    LRegistered := FResMap.TryGetValue(ARes, LKey);
    if LRegistered then
    begin
      { 2) 등록된 키가 현재 언어(.lang) 맵에 있으면 그 번역을 쓴다.
        FLock 을 쥐고 있어 쓰는 쪽이 들어오지 못하므로 읽기 잠금 없이 읽는다. }
      if not FMap.TryGetValue(LKey, Result) then
      begin
        { 3) 등록은 됐지만 현재 언어 파일에 값이 없다 — 부분 번역 상태이므로 컴파일된
          원문으로 폴백한다. 이때 미싱키 추적이 켜져 있으면 기록한다: "미싱키 0" 이
          생성기가 등록 대상 전체를 실제로 커버했는지 확인하는 유일한 수단이기 때문이다. }
        if FTrackMissing and (FMissingKeys <> nil) then
        begin
          FMissingKeys.AddOrSetValue(LKey, True);
        end;

        Result := LoadResString(ARes);
      end;

      { 주의: 등록된 주소만 캐시한다. 미등록 주소는 그 모듈이 내려갈 때 알려 줄 길이 없어,
        캐시에 남으면 같은 주소에 올라온 다른 모듈의 글자로 답하게 된다. }
      FReadLock.BeginWrite;
      try
        FResCache.AddOrSetValue(ARes, Result);
      finally
        FReadLock.EndWrite;
      end;
    end;
  finally
    System.TMonitor.Exit(FLock);
  end;

  if not LRegistered then
  begin
    Result := LoadResString(ARes);
  end;
end;

function TLang.HasKey(const AKey: string): Boolean;
begin
  EnsureLoaded;

  FReadLock.BeginRead;
  try
    Result := FMap.ContainsKey(AKey);
  finally
    FReadLock.EndRead;
  end;
end;

procedure TLang.SetTrackMissingKeys(AEnabled: Boolean);
begin
  System.TMonitor.Enter(FLock);
  try
    FTrackMissing := AEnabled;
    if AEnabled and (FMissingKeys = nil) then
    begin
      FMissingKeys := TDictionary<string, Boolean>.Create;
    end;

    // 이미 캐시된 폴백은 느린 길을 다시 타지 않아 기록되지 않는다 — 비워서 다시 지나가게 한다.
    InvalidateResCacheLocked;
  finally
    System.TMonitor.Exit(FLock);
  end;
end;

function TLang.MissingKeys: TArray<string>;
begin
  System.TMonitor.Enter(FLock);
  try
    if FMissingKeys = nil then
      Exit(nil);

    Result := FMissingKeys.Keys.ToArray;
  finally
    System.TMonitor.Exit(FLock);
  end;

  TArray.Sort<string>(Result);
end;

procedure TLang.ExportMissingKeys(const AFileName: string);
begin
  var LKeys := MissingKeys;
  var LSB := TStringBuilder.Create;
  try
    for var LKey in LKeys do
    begin
      LSB.AppendLine(LKey + '=');
    end;

    TFile.WriteAllText(AFileName, LSB.ToString, TEncoding.UTF8);
  finally
    LSB.Free;
  end;
end;
{$ENDREGION}

{$REGION 'backward-compat free functions'}
function AvailableLanguages: TArray<TPair<string, string>>;
begin
  Result := TLang.Instance.Available;
end;

function ResolveLanguage(const ASetting: string): string;
begin
  var LValue := ASetting.Trim.ToLower;

  if (LValue <> '') and (LValue <> 'auto') then
  begin
    Exit(LValue);
  end;

  { 주의: 표시 언어(UI 언어)를 본다 — 지역 형식(날짜·숫자)이 한국이어도 화면을 영어로 쓰는 사람이 있다.
    이름의 첫 마디가 언어다('ko-KR'; 'kok-IN' 은 콘칸어). }
  var LLanguage := OsDisplayLanguage + '-';
  if SameText(Copy(LLanguage, 1, Pos('-', LLanguage) - 1), 'ko') then
  begin
    Result := 'ko';
  end
  else
  begin
    Result := 'en';
  end;
end;

procedure ChangeLanguage(const ALangCode: string);
begin
  TLang.Instance.Change(ALangCode);
end;

function CurrentLang: string;
begin
  Result := TLang.Instance.CurrentName;
end;

function CurrentLangCode: string;
begin
  Result := TLang.Instance.CurrentCode;
end;

procedure ExportDefaultLang(const AFileName: string);
begin
  TLang.Instance.ExportDefault(AFileName);
end;

procedure InitLang;
begin
  TLang.Instance.Init;
end;

function LangDictJs(const AKeys: array of string): string;
begin
  Result := TLang.Instance.DictJs(AKeys);
end;

function LangMap: TDictionary<string, string>;
begin
  Result := TLang.Instance.Map;
end;

procedure RegisterLangText(const ALangCode: string; const AEmbedded: string);
begin
  TLang.Instance.RegisterText(ALangCode, AEmbedded);
end;

procedure LoadLangFile(const AFileName: string);
begin
  TLang.Instance.LoadFile(AFileName);
end;

function RegisterLanguageObserver(ACallback: TProc): Integer;
begin
  Result := TLang.Instance.RegisterObserver(ACallback);
end;

procedure UnregisterLanguageObserver(AId: Integer);
begin
  TLang.Instance.UnregisterObserver(AId);
end;

function SLang(const AKey: string): string;
begin
  Result := TLang.Instance.Localize(AKey);
end;

function SLang(const AKey: string; const AArgs: array of const): string;
begin
  Result := TLang.Instance.Localize(AKey, AArgs);
end;

function SLangDef(const AKey, ADefault: string): string;
begin
  Result := TLang.Instance.LocalizeDef(AKey, ADefault);
end;

function SLangDef(const AKey, ADefault: string; const AArgs: array of const): string;
begin
  Result := TLang.Instance.LocalizeDef(AKey, ADefault, AArgs);
end;

function HasLangKey(const AKey: string): Boolean;
begin
  Result := TLang.Instance.HasKey(AKey);
end;

procedure SetTrackMissingKeys(AEnabled: Boolean);
begin
  TLang.Instance.SetTrackMissingKeys(AEnabled);
end;

function MissingLangKeys: TArray<string>;
begin
  Result := TLang.Instance.MissingKeys;
end;

procedure ExportMissingKeys(const AFileName: string);
begin
  TLang.Instance.ExportMissingKeys(AFileName);
end;
{$ENDREGION}

{$REGION 'resourcestring 브리지 (SRes / RegisterLangStrings)'}
procedure RegisterLangStrings(const AUnitName: string; const AItems: array of TResStringItem);
begin
  TLang.Instance.RegisterResStrings(AUnitName, AItems);
end;

procedure UnregisterLangStrings(const AItems: array of TResStringItem);
begin
  { 등록 유닛의 finalization 에서 불린다. 정적 링크·BPL 어느 쪽이든 System.Lang 이 먼저
    초기화되므로 나중에 끝나지만, 종료 순서를 단정하지 않고 확인한다. }
  if not Assigned(TLang.Instance) then
  begin
    Exit;
  end;

  TLang.Instance.UnregisterResStrings(AItems);
end;

function SRes(ARes: PResStringRec): string;
begin
  { 주의: 인스턴스가 없으면(초기화 전에 이르게 불렸거나 class destructor 로 이미 내려간 뒤)
    nil 역참조 대신 컴파일된 원문으로 폴백한다. }
  if not Assigned(TLang.Instance) then
  begin
    Exit(LoadResString(ARes));
  end;

  Result := TLang.Instance.ResolveResString(ARes);
end;

function SRes(ARes: PResStringRec; const AArgs: array of const): string;
begin
  { 주의: 인스턴스가 없으면 컴파일된 원문을 그대로 서식화해 돌려준다(아래와 동일한 이유). }
  if not Assigned(TLang.Instance) then
  begin
    Exit(Format(LoadResString(ARes), AArgs));
  end;

  { 번역문(또는 폴백 원문)에 잘못된/여분의 % 서식지정자가 있으면 Format 이 예외를
    던진다. 실패 시 서식화 전 텍스트를 그대로 반환한다(Localize 계열과 동일 정책). }
  var LText := SRes(ARes);
  try
    Result := Format(LText, AArgs);
  except
    on E: Exception do
    begin
      Result := LText;
    end;
  end;
end;
{$ENDREGION}

end.
