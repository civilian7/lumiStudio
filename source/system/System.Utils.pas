/// <summary>
///   범용 유틸리티 함수 모음
/// </summary>
unit System.Utils;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Winapi.Windows,
  System.Json;
{$ENDREGION}

resourcestring
  SRandomStrCharSetEmpty = 'RandomStr: 문자 집합(ABaseChars)이 비어 있습니다';
  SRandomStrRngFailed = 'RandomStr: 보안 난수를 얻지 못했습니다(상태 0x%.8x)';
  SShellExecOK = '열었습니다';
  SShellExecEmptyTarget = '열 대상이 비어 있습니다';
  SShellExecVirtualFolder = '가상 폴더는 경로가 아니라 열 수 없습니다';
  SShellExecFailed = '셸이 열지 못했습니다';
  SUtilsShellExecuteCodeFormat = '%s(코드 %d)';

/// <summary>조건 선택. 타입 제한이 없다.</summary>
/// <remarks>
///   <para><c>System.Math.IfThen</c> 은 Integer/Int64/Double 만, <c>System.StrUtils.IfThen</c> 은
///   string 만 받는다. 객체·인터페이스·열거형·집합·레코드에는 쓸 수 없어 제네릭으로 한 번에 덮는다.</para>
///
///   <para>호출은 <c>System.Utils.IfThen(...)</c> 처럼 <b>유닛명을 붙여</b> 쓴다 — <c>System.Math</c> 나
///   <c>System.StrUtils</c> 가 함께 <c>uses</c> 되면 어느 오버로드가 불리는지 읽는 사람이 알 수 없다.</para>
///
///   <para>주의: <b>두 인자가 모두 평가된다.</b> 함수라 단락 평가가 없다. 한쪽이 다른 쪽의 <b>가드</b>인
///   자리에는 쓰면 안 되고 <c>if</c> 문으로 적어야 한다 — 컴파일은 통과하고 런타임에 범위를 벗어난
///   접근이 일어난다. 부작용이 있는 식(함수 호출, 예외 가능)도 같은 이유로 피한다. 안전한 자리는
///   양쪽이 리터럴·필드·지역변수처럼 부작용 없이 항상 평가 가능한 경우다.</para>
///   <code>
///   // 틀림 — AIndex 가 범위를 벗어나도 FList.List[AIndex] 가 평가된다
///   Result := System.Utils.IfThen&lt;TObject&gt;(AIndex &lt; FList.Count, FList.List[AIndex], nil);
///
///   // 맞음
///   if AIndex &lt; FList.Count then
///   begin
///     Result := FList.List[AIndex];
///   end
///   else
///   begin
///     Result := nil;
///   end;
///   </code>
///
///   <para>델파이는 <b>전역 제네릭 함수를 허용하지 않으므로</b>(E2530 — 12·13 모두 동일) 레코드의
///   클래스 메서드로 둔다. 두 가지 호출 형태를 제공한다:</para>
///   <code>
///   System.Utils.IfThen.Get(ACond, 10, 20);            // 타입 추론
///   System.Utils.IfThen.Get&lt;Integer&gt;(ACond, 10, 20);   // 메서드에 타입 명시
///   System.Utils.IfThen&lt;Integer&gt;.Get(ACond, 10, 20);   // 타입에 명시
///   </code>
/// </remarks>
type
  /// <summary>조건 선택(타입 추론판). 주의: 두 인자가 모두 평가된다 — 아래 remarks 참조.</summary>
  IfThen = record
    /// <summary>조건이 참이면 ATrue, 아니면 AFalse. 주의: 양쪽 모두 평가된다.</summary>
    /// <param name="ACondition">선택 조건</param>
    /// <param name="ATrue">조건이 참일 때의 값</param>
    /// <param name="AFalse">조건이 거짓일 때의 값</param>
    /// <returns>선택된 값</returns>
    class function Get<T>(ACondition: Boolean; const ATrue: T; const AFalse: T): T; overload; static; inline;
  end;

  /// <summary>조건 선택(타입 명시판). <c>System.Utils.IfThen&lt;Integer&gt;.Get(...)</c> 형태로 쓴다.
  ///   동작은 <see cref="IfThen"/> 과 같으며 주의: 두 인자가 모두 평가된다.</summary>
  IfThen<T> = record
    /// <summary>조건이 참이면 ATrue, 아니면 AFalse. 주의: 양쪽 모두 평가된다.</summary>
    /// <param name="ACondition">선택 조건</param>
    /// <param name="ATrue">조건이 참일 때의 값</param>
    /// <param name="AFalse">조건이 거짓일 때의 값</param>
    /// <returns>선택된 값</returns>
    class function Get(ACondition: Boolean; const ATrue: T; const AFalse: T): T; static; inline;
  end;

/// <summary>고해상도 휠 델타를 모아 <b>움직일 칸 수</b>로 바꿉니다.</summary>
/// <param name="ARem">아직 한 칸을 못 채운 나머지. <b>컨트롤마다 필드로 하나씩</b> 둔다.</param>
/// <param name="AWheelDelta">이번에 온 델타.</param>
/// <returns>이번에 움직일 칸 수(0 일 수 있다).</returns>
/// <remarks>
///   주의: <b>정밀 터치패드는 델타를 120 보다 <u>작게</u> 보낸다.</b> 그대로
///   <c>div WHEEL_DELTA</c> 하면 <b>0 이 되어 아무 일도 일어나지 않는다</b> — 손가락을
///   굴려도 목록이 꿈쩍 않는다. 남은 델타를 모아 두었다가 한 칸이 차면 그때 움직인다.
///   주의: <b>방향이 바뀌면 모아 둔 것을 버린다</b> — 안 그러면 위로 굴리다 아래로 바꿀 때
///     앞의 찌꺼기가 첫 칸을 삼킨다.
///   주의: <b>여기 있는 이유</b>: 같은 코드가 드롭다운·값목록·헥스뷰·터미널 네 곳에 있었다.
///     <c>FBControls</c> 와 <c>FBSerial</c> 이 함께 무는 가장 낮은 자리가 <c>FBCore</c> 라
///     여기 둔다(직렬 패키지가 컨트롤 라이브러리를 물게 할 수는 없다).
/// </remarks>
/// <example>
///   <code>
///   FScrollTop := FScrollTop - SCWheelNotches(FWheelRem, AWheelDelta) * RowHeightPx;
///   </code>
/// </example>
function SCWheelNotches(var ARem: Integer; AWheelDelta: Integer): Integer;

/// <summary>
///   TJsonObject 자동 생명주기 래퍼. PostWebMessage 등의 일회성 JSON 빌더 단순화.
/// </summary>
/// <param name="AProc">
///   JsonObject 에 필드를 채우는 익명 메서드
/// </param>
/// <returns>
///   JSON 문자열
/// </returns>
function BuildJson(AProc: TProc<TJsonObject>): string;

/// <summary>
///   TStringBuilder 자동 생명주기 래퍼.
///   `LSB := TStringBuilder.Create; try ... Result := LSB.ToString; finally LSB.Free; end`
///   패턴을 1줄로 단축합니다.
/// </summary>
/// <param name="AProc">
///   StringBuilder 에 컨텐츠를 추가하는 익명 메서드
/// </param>
/// <returns>
///   최종 문자열
/// </returns>
function BuildString(AProc: TProc<System.SysUtils.TStringBuilder>): string;

/// <summary>
///   바이트 배열의 매직바이트로 파일 타입을 감지합니다.
/// </summary>
/// <param name="AData">
///   바이트 배열
/// </param>
/// <returns>
///   타입 문자열 (PNG, JPEG, GIF, BMP, PDF, ZIP, SQLite) 또는 빈 문자열
/// </returns>
function DetectFileType(const AData: TBytes): string;

/// <summary>길이 누출 외에는 <b>상수 시간</b>인 문자열 비교. 비밀 값 대조에 쓴다.</summary>
/// <param name="A">받은 값(키·토큰·서명).</param>
/// <param name="B">기대하는 값.</param>
/// <returns>같으면 True.</returns>
/// <remarks>
///   <para>주의: <b>단순 <c>=</c> 비교는 앞자리가 어긋나는 순간 반환한다</b> — 응답 시간을
///   재면 키를 <b>한 글자씩</b> 알아낼 수 있다(타이밍 공격). API 키·세션 토큰·HMAC 서명을
///   대조할 때는 반드시 이것을 쓴다.</para>
///
///   <para>주의: <b>길이는 새어 나간다.</b> 길이가 다르면 즉시 False 다 — 문자열 비교로는
///   피할 수 없고, 실용적으로도 키 길이는 대개 공개된 규격이라 문제가 되지 않는다.</para>
///
///   <para>주의: <b>여기 있는 이유</b>: 같은 함수를 <c>Net.OAuthServer</c>·<c>Net.HttpAuth</c>·
///   <c>SCRest.Admin</c> 이 각자 <c>implementation</c> 안에 두고 있었다. 세 번째 사용처가
///   생기자 공개 헬퍼로 올렸다 — 보안 원시함수가 여러 벌이면 <b>그중 하나만 고쳐지는</b>
///   일이 생긴다.</para>
/// </remarks>
function ConstTimeEqual(const A, B: string): Boolean;

/// <summary>
///   JS 문자열 리터럴용 이스케이프. 작은따옴표 래핑 시 안전.
/// </summary>
function EscapeJS(const AText: string): string;

/// <summary>
///   위치 기반 문자열 포맷. {{0}}, {{1}} 등을 인자로 치환합니다.
///   타입 구분 없이 모든 인자를 문자열로 변환합니다.
/// </summary>
/// <param name="AFmt">
///   포맷 문자열 ({{0}}, {{1}}, ...)
/// </param>
/// <param name="AArgs">
///   치환 인자 (문자열, 정수, 실수 등)
/// </param>
function FormatEx(const AFmt: string; const AArgs: array of const): string;

/// <summary>
///   바이트 크기를 사람이 읽기 쉬운 형태로 변환합니다.
/// </summary>
/// <returns>
///   '1.2 KB', '3.4 MB', '512 bytes'
/// </returns>
function FormatHumanBytes(ABytes: Int64): string;

/// <summary>
///   숫자를 사람이 읽기 쉬운 형태로 변환합니다.
/// </summary>
/// <param name="AValue">
///   변환할 숫자
/// </param>
/// <param name="ASuffix">
///   단위 접미사 (예: 'rows', 'bytes'). 빈 문자열이면 생략.
/// </param>
/// <returns>
///   '1,234 rows', '45.3K rows', '1.5M rows'
/// </returns>
function FormatHumanNumber(AValue: Int64; const ASuffix: string = ''): string;

/// <summary>
///   EXE 파일의 버전 정보를 반환합니다.
/// </summary>
/// <returns>
///   'Major.Minor.Patch.Build' 형식 문자열
/// </returns>
function GetAppVersion: string;

/// <summary>
///   DetectFileType 결과가 이미지 타입인지 반환합니다.
/// </summary>
function IsImageType(const AType: string): Boolean;

/// <summary>
///   바이트 배열이 텍스트(UTF-8/ASCII)인지 판별합니다.
/// </summary>
function IsTextData(const AData: TBytes): Boolean;

/// <summary>
///   JS 문자열 리터럴로 변환 (작은따옴표 포함 래핑).
///   예: JsQuote('hello') = '''hello''' → JS 에서 'hello'.
///   스크립트 조립 시 concat 실수 줄이기 위한 헬퍼.
/// </summary>
function JsQuote(const AText: string): string; inline;

/// <summary>
///   OutputDebugString 래퍼. PChar 변환 없이 문자열을 직접 전달합니다.
/// </summary>
/// <param name="AMsg">
///   디버그 메시지
/// </param>
procedure ODS(const AMsg: string); overload;

/// <summary>
///   OutputDebugString 래퍼 (Format 버전).
/// </summary>
/// <param name="AFmt">
///   포맷 문자열
/// </param>
/// <param name="AArgs">
///   포맷 인자
/// </param>
procedure ODS(const AFmt: string; const AArgs: array of const); overload;

type
  /// <summary>셸 「열기」 요청의 결과 구분.</summary>
  TShellExecuteStatus = (
    sesOK,
    sesEmptyTarget,
    sesVirtualFolder,
    sesFailed
  );

  /// <summary><c>TShellExecuteStatus</c> 를 사람이 읽을 문구로 바꿉니다.</summary>
  TShellExecuteStatusHelper = record helper for TShellExecuteStatus
    /// <summary>상태를 설명하는 한 줄 문구를 반환합니다.</summary>
    /// <returns>UI·로그에 그대로 실을 수 있는 문장.</returns>
    function ToString: string;
  end;

  /// <summary>
  ///   <c>SCShellExecute</c> 의 상세 결과. 성공 여부뿐 아니라 <b>왜 실패했는지</b>와
  ///   셸이 돌려준 원시 코드를 함께 담습니다.
  /// </summary>
  TShellExecuteResult = record
    /// <summary>결과 구분.</summary>
    Status: TShellExecuteStatus;
    /// <summary>
    ///   <c>ShellExecute</c> 가 돌려준 원시 값. 셸을 부르기도 전에 걸러진 경우(빈 대상·가상 폴더)는 0.
    /// </summary>
    Code: NativeUInt;
    /// <summary>성공 여부(<c>Status = sesOK</c>).</summary>
    function IsOK: Boolean;
    /// <summary>실패 사유 문구. 셸이 실패한 경우 원시 코드를 덧붙입니다.</summary>
    function ToString: string;
  end;

/// <summary>
///   문서·URL·실행 파일을 셸에 넘겨 연결된 프로그램으로 엽니다.
///   저장소 전체의 「열기」는 이 함수 하나를 거칩니다 — 동작을 바꿀 일이 생기면 여기만 고칩니다.
/// </summary>
/// <param name="ATarget">열 대상(파일 경로·URL·<c>mailto:</c> 등). 빈 문자열이면 아무 일도 하지 않고 False.</param>
/// <param name="AParams">대상이 실행 파일일 때 넘길 인자. 빈 문자열이면 넘기지 않습니다.</param>
/// <param name="ADirectory">작업 디렉터리. 빈 문자열이면 셸이 정합니다.</param>
/// <param name="AVerb">동사. 기본은 <c>'open'</c>. 빈 문자열이면 <b>대상의 기본 동사</b>를 씁니다.</param>
/// <param name="AShowCmd">창 표시 방식(<c>SW_*</c>).</param>
/// <param name="AOwner">오류 상자의 소유 창. 0 이면 바탕 화면.</param>
/// <returns>열기에 성공했으면 True.</returns>
/// <remarks>
///   <para>주의: <b>가상 폴더(<c>::{GUID}</c>)는 경로가 아니므로 조용히 실패시킵니다.</b>
///   「내 PC」같은 셸 항목을 그대로 넘기면 셸이 엉뚱한 이름의 파일을 찾다 오류 상자를 띄운다.</para>
///
///   <para>주의: <b><c>ShellExecute</c> 는 32 이하를 오류 코드로 돌려준다</b>(레거시 규약 —
///   성공하면 32 를 넘는 인스턴스 핸들이다). 그 판정이 호출부마다 흩어져 있었고
///   더러는 아예 없었다. 이제 여기 한 곳에만 있다.</para>
/// </remarks>
function SCShellExecute(const ATarget: string; const AParams: string = '';
  const ADirectory: string = ''; const AVerb: string = 'open';
  AShowCmd: Integer = SW_SHOWNORMAL; AOwner: HWND = 0): Boolean; overload;

/// <summary>
///   <c>SCShellExecute</c> 와 같되 <b>실패 사유</b>를 함께 돌려줍니다.
/// </summary>
/// <param name="ATarget">열 대상(파일 경로·URL 등).</param>
/// <param name="AResult">결과 구분과 셸 원시 코드.</param>
/// <param name="AParams">대상이 실행 파일일 때 넘길 인자.</param>
/// <param name="ADirectory">작업 디렉터리.</param>
/// <param name="AVerb">동사. 빈 문자열이면 기본 동사.</param>
/// <param name="AShowCmd">창 표시 방식(<c>SW_*</c>).</param>
/// <param name="AOwner">오류 상자의 소유 창.</param>
/// <returns>열기에 성공했으면 True.</returns>
function SCShellExecute(const ATarget: string; out AResult: TShellExecuteResult;
  const AParams: string = ''; const ADirectory: string = ''; const AVerb: string = 'open';
  AShowCmd: Integer = SW_SHOWNORMAL; AOwner: HWND = 0): Boolean; overload;

/// <summary>
///   SQL 텍스트를 HTML로 변환합니다. 키워드를 굵게 표시합니다.
/// </summary>
/// <param name="ASQL">
///   SQL 원본 텍스트
/// </param>
/// <returns>
///   &lt;html&gt; 접두어가 포함된 HTML 문자열
/// </returns>
function SqlToHtml(const ASQL: string): string;

/// <summary>
///   액셀러레이터 마크업을 제거한 캡션을 반환합니다.
///   한글 스타일 `(&X)` 블록은 통째로 (앞 공백 포함) 제거, 영문 `&X` 는 `&` 만 제거.
///   메뉴 항목 문자열을 툴바 버튼 라벨로 재사용할 때 쓰입니다.
/// </summary>
function StripCaptionAccelerator(const AText: string): string;

/// <summary>
///   캡션에서 액셀러레이터 문자를 추출하여 대문자로 반환합니다.
///   한글 스타일 `(&X)` 또는 영문 스타일 `&X` 패턴을 인식합니다.
///   `&&` 는 리터럴 `&` 이므로 무시합니다.
/// </summary>
/// <param name="AText">캡션 문자열 (예: `파일(&F)`, `&File`)</param>
/// <returns>액셀러레이터 문자 (대문자). 없으면 `#0`.</returns>
function GetCaptionAccelerator(const AText: string): Char;

/// <summary>
///   메뉴 표시용 캡션을 반환합니다. `&` 기호만 제거하고 mnemonic 글자/괄호는 보존합니다.
///   한글: `파일(&F)` → `파일(F)`. 영문: `&File` → `File`.
///   `&&` 는 리터럴 `&` 로 변환합니다.
/// </summary>
/// <param name="AText">원본 캡션</param>
/// <param name="AMnemonicPos">결과 문자열 내 밑줄 칠 글자의 1-based 위치. 없으면 -1.</param>
/// <param name="AMnemonicLen">밑줄 칠 글자 수 (현재 항상 1 또는 0).</param>
/// <returns>표시용 캡션 문자열</returns>
function StripAccelKeepMnemonic(const AText: string; out AMnemonicPos: Integer; out AMnemonicLen: Integer): string;

/// <summary>
///   실행 파일이 위치한 디렉터리 경로(끝 구분자 포함)를 반환합니다.
/// </summary>
function AppPath: string;

/// <summary>
///   실행 파일명(확장자 제외)을 반환합니다.
/// </summary>
function AppName: string;

type
  /// <summary>
  ///   범용 유틸리티 (문자열 인코딩 자동 감지, Hex 변환, GUID 등)
  /// </summary>
  TUtils = class
  private
    /// <summary>
    ///   버퍼 내용이 UTF8 인코딩 문자열인지 판단
    /// </summary>
    class function IsUTF8(const ABuf: Pointer; const ABufSize: Integer): Boolean; static;
    /// <summary>
    ///   버퍼 내 문자열의 인코딩을 감지하고 BOM 길이를 반환
    /// </summary>
    class function GetBufEncoding(const ABuf: Pointer; const ABufSize: Integer; var AEncoding: TEncoding; const ADefaultEncoding: TEncoding): Integer; static;
  public
    /// <summary>새 GUID를 하이픈과 중괄호 없이 32자리 16진수 문자열로 반환한다.</summary>
    class function GetGUID: string; static;
    /// <summary>
    ///   지정한 문자 집합에서 ASize 길이의 임의 문자열을 생성합니다.
    ///   난수는 OS CSPRNG(BCryptGenRandom)에서 취득하며,
    ///   편향 없는 거부 표본추출(rejection sampling)로 문자 인덱스를 선택합니다.
    ///   따라서 토큰/비밀번호/식별자 등 보안 용도에 사용해도 안전합니다.
    /// </summary>
    /// <param name="ABaseChars">생성에 사용할 문자 집합(1자 이상).</param>
    /// <param name="ASize">생성할 문자열 길이(0 이상).</param>
    /// <returns>임의 문자열. ASize 가 0 이하면 빈 문자열.</returns>
    /// <exception cref="EArgumentException">ABaseChars 가 비어 있으면 발생.</exception>
    class function RandomStr(const ABaseChars: string; ASize: Integer): string; static;
    /// <summary>두 문자열에서 양쪽에 연속된 숫자가 나오면 정수값으로 비교하고, 그 외에는 문자 순서로 비교한다.</summary>
    /// <param name="AIgnoreCase">True이면 문자를 대문자로 변환해 비교한다.</param>
    /// <returns>첫 번째 문자열이 앞서면 -1, 같으면 0, 뒤서면 1.</returns>
    /// <remarks>주의: Int64로 변환할 수 없는 숫자 구간은 -1로 비교한다.</remarks>
    class function CompareStringIncludeNumber(const AStr1, AStr2: string; const AIgnoreCase: Boolean = False): Integer; static;

    // 메모리 데이터를 소문자 16진수 문자열로 변환(RTL 내장 변환은 대문자 출력)
    /// <summary>입력 버퍼의 ABufSize 바이트를 바이트당 두 자리의 소문자 16진수로 변환해 AText에 쓴다.</summary>
    /// <remarks>주의: AText에는 ABufSize의 두 배만큼 문자를 쓸 공간이 필요하며, 끝에 널 문자를 쓰지 않는다.</remarks>
    class procedure BinToHex(ABinBuf: Pointer; ABufSize: Integer; AText: PChar); overload; static;
    /// <summary>입력 버퍼의 ABufSize 바이트를 소문자 16진수 문자열로 반환한다.</summary>
    class function BinToHex(ABinBuf: Pointer; ABufSize: Integer): string; overload; static; inline;
    /// <summary>바이트 배열의 AOffset부터 ACount 바이트를 소문자 16진수 문자열로 반환한다.</summary>
    class function BytesToHex(const ABytes: TBytes; AOffset, ACount: Integer): string; overload; static; inline;
    /// <summary>바이트 배열 전체를 소문자 16진수 문자열로 반환한다.</summary>
    class function BytesToHex(const ABytes: TBytes): string; overload; static; inline;

    /// <summary>16진수 문자 한 자리를 대소문자 구분 없이 0부터 15까지의 값으로 변환해 AByte에 담는다.</summary>
    /// <returns>유효한 16진수 문자이면 True, 그 외에는 False.</returns>
    class function HexCharToByte(const AHexChar: Char; out AByte: Byte): Boolean; static;

    // 버퍼 안 문자열의 인코딩을 자동 감지하여 문자열로 디코딩
    /// <summary>버퍼의 ABufSize 바이트에서 인코딩을 감지하거나 지정한 인코딩으로 문자열을 읽고, 해당 BOM은 건너뛴다.</summary>
    /// <param name="AEncoding">nil이면 BOM과 UTF-8 여부를 확인하고, 둘 다 해당하지 않으면 TEncoding.Default를 사용한다.</param>
    class function GetString(const AStrBuf: PByte; ABufSize: Integer; const AEncoding: TEncoding = nil): string; overload; static;
    /// <summary>바이트 배열의 AIndex부터 ACount 바이트를 자동 감지하거나 지정한 인코딩으로 디코딩한다.</summary>
    class function GetString(const AStrBytes: TBytes; AIndex, ACount: Integer; const AEncoding: TEncoding = nil): string; overload; static;
    /// <summary>바이트 배열 전체를 자동 감지하거나 지정한 인코딩으로 디코딩한다.</summary>
    class function GetString(const AStrBytes: TBytes; const AEncoding: TEncoding = nil): string; overload; static;
    /// <summary>스트림의 처음부터 전체 내용을 자동 감지하거나 지정한 인코딩으로 디코딩한다.</summary>
    /// <remarks>주의: TCustomMemoryStream은 현재 위치를 유지하며, 그 외 스트림은 읽은 뒤 위치가 끝으로 이동한다.</remarks>
    class function GetString(const AStrStream: TStream; const AEncoding: TEncoding = nil): string; overload; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Character,
  Winapi.ShellAPI,
  System.Log,
  System.Lang;
{$ENDREGION}

function SCWheelNotches(var ARem: Integer; AWheelDelta: Integer): Integer;
begin
  if (ARem <> 0) and ((ARem > 0) <> (AWheelDelta > 0)) then
  begin
    ARem := 0;
  end;

  Inc(ARem, AWheelDelta);

  Result := ARem div WHEEL_DELTA;
  Dec(ARem, Result * WHEEL_DELTA);
end;


class function IfThen.Get<T>(ACondition: Boolean; const ATrue: T; const AFalse: T): T;
begin
  { 두 인자는 호출 시점에 이미 평가돼 들어온다 — 여기서 고를 뿐이다. 가드 용도로 쓰면
    안 되는 이유가 이것이며, 선언부 remarks 에 적어 두었다. }
  if ACondition then
  begin
    Result := ATrue;
  end
  else
  begin
    Result := AFalse;
  end;
end;

class function IfThen<T>.Get(ACondition: Boolean; const ATrue: T; const AFalse: T): T;
begin
  if ACondition then
  begin
    Result := ATrue;
  end
  else
  begin
    Result := AFalse;
  end;
end;

{$REGION 'Private helpers'}
{ '[Tag] 나머지...' 패턴에서 Tag 와 본문 분리. 없으면 Tag 빈 문자열.
  기존 252+ 호출이 `ODS('[Something] ...')` 포맷을 이미 따르고 있어 자동 카테고리 연동. }
procedure ExtractTag(const AFullMsg: string; out ATag, ABody: string);
begin
  ATag := '';
  ABody := AFullMsg;
  if (Length(AFullMsg) < 3) or (AFullMsg[1] <> '[') then
    Exit;

  var LClose := Pos(']', AFullMsg);
  if LClose < 3 then
    Exit;

  ATag := Copy(AFullMsg, 2, LClose - 2);
  ABody := Trim(Copy(AFullMsg, LClose + 1, MaxInt));
end;

function VRecToStr(const AValue: TVarRec): string;
begin
  case AValue.VType of
    vtInteger:
      Result := IntToStr(AValue.VInteger);
    vtBoolean:
      Result := BoolToStr(AValue.VBoolean, True);
    vtChar:
      Result := string(AValue.VChar);
    vtWideChar:
      Result := AValue.VWideChar;
    vtString:
      Result := string(AValue.VString^);
    vtAnsiString:
      Result := string(AnsiString(AValue.VAnsiString));
    vtWideString:
      Result := string(WideString(AValue.VWideString));
    vtUnicodeString:
      Result := string(AValue.VUnicodeString);
    vtExtended:
      Result := FloatToStr(AValue.VExtended^);
    vtCurrency:
      Result := CurrToStr(AValue.VCurrency^);
    vtInt64:
      Result := IntToStr(AValue.VInt64^);
    vtPointer:
      if AValue.VPointer = nil then
        Result := ''
      else
        Result := IntToHex(NativeUInt(AValue.VPointer));
    vtObject:
      if AValue.VObject = nil then
        Result := ''
      else
        Result := AValue.VObject.ClassName;
    vtVariant:
      Result := string(AValue.VVariant^);
  else
    Result := '';
  end;
end;
{$ENDREGION}

{$REGION 'Standalone'}

function BuildJson(AProc: TProc<TJsonObject>): string;
begin
  var LObj := TJsonObject.Create;
  try
    if Assigned(AProc) then
      AProc(LObj);

    Result := LObj.ToJSON;
  finally
    LObj.Free;
  end;
end;

function BuildString(AProc: TProc<System.SysUtils.TStringBuilder>): string;
begin
  var LSB := System.SysUtils.TStringBuilder.Create;
  try
    if Assigned(AProc) then
      AProc(LSB);

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function DetectFileType(const AData: TBytes): string;
begin
  Result := '';
  if Length(AData) < 4 then
    Exit;

  { PNG }
  if (AData[0] = $89) and (AData[1] = $50) and (AData[2] = $4E) and (AData[3] = $47) then
    Exit('PNG');

  { JPEG }
  if (AData[0] = $FF) and (AData[1] = $D8) then
    Exit('JPEG');

  { GIF }
  if (AData[0] = $47) and (AData[1] = $49) and (AData[2] = $46) then
    Exit('GIF');

  { BMP }
  if (AData[0] = $42) and (AData[1] = $4D) then
    Exit('BMP');

  { PDF }
  if (AData[0] = $25) and (AData[1] = $50) and (AData[2] = $44) and (AData[3] = $46) then
    Exit('PDF');

  { ZIP/XLSX/DOCX }
  if (AData[0] = $50) and (AData[1] = $4B) and (AData[2] = $03) and (AData[3] = $04) then
    Exit('ZIP');

  { SQLite }
  if (Length(AData) >= 6) and (AData[0] = $53) and (AData[1] = $51) and
     (AData[2] = $4C) and (AData[3] = $69) and (AData[4] = $74) and (AData[5] = $65) then
    Exit('SQLite');
end;

function ConstTimeEqual(const A, B: string): Boolean;
begin
  // 주의: <b>길이가 다르면 즉시 False</b> — 길이는 어차피 새어 나가고, 여기서 맞추려 해도
  //   문자열 비교로는 감출 수 없다.
  if Length(A) <> Length(B) then
  begin
    Exit(False);
  end;

  // 주의: <b>일치해도 끝까지 돈다.</b> 중간에 <c>Exit</c> 하면 상수 시간이 아니다 —
  //   그것이 이 함수를 만든 이유 전부다.
  var LDiff := 0;
  for var I := Low(A) to High(A) do
  begin
    LDiff := LDiff or (Ord(A[I]) xor Ord(B[I]));
  end;

  Result := LDiff = 0;
end;

function EscapeJS(const AText: string): string;
begin
  var LSB := TStringBuilder.Create(Length(AText) + 16);
  try
    for var I := 1 to Length(AText) do
    begin
      case AText[I] of
        '\':
          LSB.Append('\\');
        '''':
          LSB.Append('\''');
        '"':
          LSB.Append('\"');
        '<':
          LSB.Append('\x3C');
        '>':
          LSB.Append('\x3E');
        #10:
          LSB.Append('\n');
        #13: ; { skip CR }
        #9:
          LSB.Append('\t');
        #0:
          LSB.Append('\0');
      else
        LSB.Append(AText[I]);
      end;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function FormatEx(const AFmt: string; const AArgs: array of const): string;
begin
  Result := AFmt;
  for var I := High(AArgs) downto 0 do
    Result := Result.Replace('{{' + IntToStr(I) + '}}', VRecToStr(AArgs[I]));
end;

function FormatHumanBytes(ABytes: Int64): string;
begin
  if ABytes >= 1073741824 then
    Result := FormatFloat('#,##0.0', ABytes / 1073741824) + ' GB'
  else
  if ABytes >= 1048576 then
    Result := FormatFloat('#,##0.0', ABytes / 1048576) + ' MB'
  else
  if ABytes >= 1024 then
    Result := FormatFloat('#,##0.0', ABytes / 1024) + ' KB'
  else
    Result := IntToStr(ABytes) + ' bytes';
end;

function FormatHumanNumber(AValue: Int64; const ASuffix: string): string;
begin
  if AValue >= 1000000000 then
    Result := FormatFloat('#,##0.0', AValue / 1000000000) + 'G'
  else
  if AValue >= 1000000 then
    Result := FormatFloat('#,##0.0', AValue / 1000000) + 'M'
  else
  if AValue >= 1000 then
    Result := FormatFloat('#,##0.0', AValue / 1000) + 'K'
  else
    Result := FormatFloat('#,##0', AValue);

  if ASuffix <> '' then
    Result := Result + ' ' + ASuffix;
end;

function GetAppVersion: string;
begin
  Result := '0.0.0.0';

  var LDummy: DWORD := 0;
  var LSize := GetFileVersionInfoSize(PChar(ParamStr(0)), LDummy);
  if LSize = 0 then
    Exit;

  var LData: TBytes;
  SetLength(LData, LSize);
  if not GetFileVersionInfo(PChar(ParamStr(0)), 0, LSize, @LData[0]) then
    Exit;

  { LInfo 역참조 전에 길이 검증 — 손상/스트립된 버전 리소스에서 VerQueryValue 가
    True 를 반환하면서도 LLen 이 구조체보다 작으면 경계 밖 읽기가 된다. }
  var LInfo: PVSFixedFileInfo;
  var LLen: UINT;
  if VerQueryValue(@LData[0], '\', Pointer(LInfo), LLen) and (LInfo <> nil) and (LLen >= SizeOf(TVSFixedFileInfo)) then
    Result := Format('%d.%d.%d.%d',
      [HiWord(LInfo.dwFileVersionMS),
       LoWord(LInfo.dwFileVersionMS),
       HiWord(LInfo.dwFileVersionLS),
       LoWord(LInfo.dwFileVersionLS)]);
end;

function IsImageType(const AType: string): Boolean;
begin
  Result := (AType = 'PNG') or (AType = 'JPEG') or (AType = 'GIF') or (AType = 'BMP');
end;

function IsTextData(const AData: TBytes): Boolean;
begin
  var LLen := Length(AData);
  if LLen = 0 then
    Exit(False);

  { UTF-8 BOM }
  if (LLen >= 3) and (AData[0] = $EF) and (AData[1] = $BB) and (AData[2] = $BF) then
    Exit(True);

  { 최대 4KB 샘플링: 제어문자(0x00~0x08, 0x0E~0x1F except TAB/LF/CR) 비율 검사 }
  var LSample := LLen;
  if LSample > 4096 then
    LSample := 4096;

  var LNonText := 0;
  for var I := 0 to LSample - 1 do
  begin
    var LB := AData[I];
    if (LB < 32) and (LB <> 9) and (LB <> 10) and (LB <> 13) then
      Inc(LNonText);
  end;

  Result := LNonText = 0;
end;

function JsQuote(const AText: string): string;
begin
  Result := '''' + EscapeJS(AText) + '''';
end;

procedure ODS(const AMsg: string);
begin
  { ODS 는 개발용 추적 — 릴리즈에서는 전체 no-op. OutputDebugString 뿐 아니라
    TLog.Debug 라우팅·ExtractTag 파싱까지 통째로 DEBUG 가드해 릴리즈 오버헤드를 0 으로. }
  {$IFDEF DEBUG}
  OutputDebugString(PChar(AMsg));
  var LTag, LBody: string;
  ExtractTag(AMsg, LTag, LBody);
  try
    if TLog.Instance <> nil then
      TLog.Instance.Debug(LBody, LTag);
  except
    { 로그 기록 실패는 무시 — 진단용이므로 원본 흐름 방해 금지 }
  end;
  {$ENDIF}
end;

procedure ODS(const AFmt: string; const AArgs: array of const);
begin
  { 릴리즈에선 Format 비용도 들이지 않도록 호출 자체를 가드 }
  {$IFDEF DEBUG}
  ODS(Format(AFmt, AArgs));
  {$ENDIF}
end;

function TShellExecuteStatusHelper.ToString: string;
begin
  case Self of
    sesOK:
      begin
        Result := SShellExecOK;
      end;
    sesEmptyTarget:
      begin
        Result := SShellExecEmptyTarget;
      end;
    sesVirtualFolder:
      begin
        Result := SShellExecVirtualFolder;
      end;
  else
    begin
      Result := SShellExecFailed;
    end;
  end;
end;

function TShellExecuteResult.IsOK: Boolean;
begin
  Result := Status = sesOK;
end;

function TShellExecuteResult.ToString: string;
begin
  Result := Status.ToString;
  if Status = sesFailed then
  begin
    Result := Format(SUtilsShellExecuteCodeFormat, [Result, Code]);
  end;
end;

function SCShellExecute(const ATarget: string; const AParams: string;
  const ADirectory: string; const AVerb: string;
  AShowCmd: Integer; AOwner: HWND): Boolean;
var
  LResult: TShellExecuteResult;
begin
  Result := SCShellExecute(ATarget, LResult, AParams, ADirectory, AVerb, AShowCmd, AOwner);
end;

function SCShellExecute(const ATarget: string; out AResult: TShellExecuteResult;
  const AParams: string; const ADirectory: string; const AVerb: string;
  AShowCmd: Integer; AOwner: HWND): Boolean;

  // 빈 문자열은 nil 로 넘긴다 — 셸은 «없음»과 «빈 문자열»을 같게 다루지 않는다.
  function PCharOrNil(const AValue: string): PChar;
  begin
    if AValue = '' then
    begin
      Result := nil;
    end
    else
    begin
      Result := PChar(AValue);
    end;
  end;

begin
  AResult.Code := 0;

  if ATarget = '' then
  begin
    AResult.Status := sesEmptyTarget;
    Result := False;
    Exit;
  end;

  // 주의: 가상 폴더(::{GUID})는 경로가 아니므로 ShellExecute 로 열 수 없다 — 조용히 실패시킨다.
  //   그대로 넘기면 셸이 그 이름의 파일을 찾다 오류 상자를 띄운다.
  if ATarget.StartsWith('::') then
  begin
    AResult.Status := sesVirtualFolder;
    Result := False;
    Exit;
  end;

  AResult.Code := Winapi.ShellAPI.ShellExecute(AOwner, PCharOrNil(AVerb), PChar(ATarget),
    PCharOrNil(AParams), PCharOrNil(ADirectory), AShowCmd);

  { 주의: 32 이하는 오류 코드다(ShellExecute 의 레거시 규약). 이 판정은 여기에만 둔다. }
  Result := AResult.Code > 32;

  if Result then
  begin
    AResult.Status := sesOK;
  end
  else
  begin
    AResult.Status := sesFailed;
  end;
end;

function SqlToHtml(const ASQL: string): string;
const
  CKeywords: array[0..29] of string = (
    'SELECT', 'FROM', 'WHERE', 'AND', 'OR', 'NOT',
    'INSERT', 'INTO', 'VALUES', 'UPDATE', 'SET', 'DELETE',
    'CREATE', 'ALTER', 'DROP', 'TABLE', 'INDEX', 'VIEW',
    'JOIN', 'LEFT', 'RIGHT', 'INNER', 'OUTER', 'ON',
    'ORDER', 'BY', 'GROUP', 'HAVING', 'LIMIT', 'AS');
begin
  { O(n²) 문자열 concat → TStringBuilder (대용량 SQL 성능) }
  var LSB := TStringBuilder.Create(Length(ASQL) + 32);
  try
    LSB.Append('<html>');

    var LPos := 1;
    var LLen := Length(ASQL);
    while LPos <= LLen do
    begin
      var LCh := ASQL[LPos];

      if LCh = #13 then
      begin
        Inc(LPos);
        Continue;
      end;

      if LCh = #10 then
      begin
        LSB.Append('<br>');
        Inc(LPos);
        Continue;
      end;

      if CharInSet(LCh, ['A'..'Z', 'a'..'z', '_']) then
      begin
        var LStart := LPos;
        while (LPos <= LLen) and CharInSet(ASQL[LPos], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
          Inc(LPos);

        var LWord := Copy(ASQL, LStart, LPos - LStart);

        var LIsKW := False;
        for var I := 0 to High(CKeywords) do
        begin
          if SameText(LWord, CKeywords[I]) then
          begin
            LIsKW := True;
            Break;
          end;
        end;

        if LIsKW then
          LSB.Append('<b>').Append(LWord.ToUpper).Append('</b>')
        else
          LSB.Append(LWord);
      end
      else
      begin
        LSB.Append(LCh);
        Inc(LPos);
      end;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function StripCaptionAccelerator(const AText: string): string;
begin
  if AText = '' then
    Exit('');

  { 1단계: 한글 스타일 `(&X)` 블록 통째로 제거 — 앞 공백도 함께 }
  SetLength(Result, Length(AText));
  var LLen := 0;
  var I := 1;
  while I <= Length(AText) do
  begin
    { ' (&X)' 또는 '(&X)' 패턴 — 5/4글자 통째로 skip }
    if (I + 3 <= Length(AText)) and
       (AText[I] = '(') and (AText[I + 1] = '&') and (AText[I + 3] = ')') then
    begin
      { 앞 공백 1개 제거 (있으면) }
      if (LLen > 0) and (Result[LLen] = ' ') then
        Dec(LLen);

      Inc(I, 4);
      Continue;
    end;

    Inc(LLen);
    Result[LLen] := AText[I];
    Inc(I);
  end;
  SetLength(Result, LLen);

  { 2단계: 영문 스타일 `&X` — `&` 만 제거 (`&&` 는 리터럴 `&` 로 보존) }
  if Pos('&', Result) > 0 then
    Result := Result.Replace('&&', #1, [rfReplaceAll])
                   .Replace('&', '', [rfReplaceAll])
                   .Replace(#1, '&', [rfReplaceAll]);
end;

function GetCaptionAccelerator(const AText: string): Char;
var
  I: Integer;
begin
  Result := #0;

  if AText = '' then
  begin
    Exit;
  end;

  { 한글 스타일: `(&X)` — `(` + `&` + 문자 + `)` }
  I := 1;
  while I <= Length(AText) - 3 do
  begin
    if (AText[I] = '(') and (AText[I + 1] = '&') and (AText[I + 3] = ')') then
    begin
      Result := UpCase(AText[I + 2]);
      Exit;
    end;

    Inc(I);
  end;

  { 영문 스타일: `&X` — `&&` 는 리터럴이므로 skip }
  I := 1;
  while I <= Length(AText) do
  begin
    if AText[I] = '&' then
    begin
      if (I + 1 <= Length(AText)) and (AText[I + 1] = '&') then
      begin
        { `&&` — 리터럴 & 이므로 2글자 건너뜀 }
        Inc(I, 2);
      end
      else
      if I + 1 <= Length(AText) then
      begin
        Result := UpCase(AText[I + 1]);
        Exit;
      end
      else
      begin
        Inc(I);
      end;
    end
    else
    begin
      Inc(I);
    end;
  end;
end;

function StripAccelKeepMnemonic(const AText: string; out AMnemonicPos: Integer; out AMnemonicLen: Integer): string;
var
  I: Integer;
  LFoundPos: Integer;
  LHasKoreanBlock: Boolean;
begin
  AMnemonicPos := -1;
  AMnemonicLen := 0;

  if AText = '' then
  begin
    Result := '';
    Exit;
  end;

  { I-2: GetCaptionAccelerator 와 우선순위 통일 — 한글 `(&X)` 블록이 있으면 영문
    `&Y` 마커는 mnemonic 위치 기록에서 무시한다. 둘 다 없거나 한글만/영문만인
    기존 단일-마커 캡션의 동작은 변경 없음. }
  LHasKoreanBlock := False;
  for var J := 1 to Length(AText) - 3 do
  begin
    if (AText[J] = '(') and (AText[J + 1] = '&') and (AText[J + 3] = ')') then
    begin
      LHasKoreanBlock := True;
      Break;
    end;
  end;

  var LSB := TStringBuilder.Create(Length(AText));
  try
    LFoundPos := -1;
    I := 1;
    while I <= Length(AText) do
    begin
      { 한글 스타일: `(&X)` — `&` 만 제거, 나머지 보존 }
      if (I + 3 <= Length(AText)) and (AText[I] = '(') and (AText[I + 1] = '&') and (AText[I + 3] = ')') then
      begin
        { `(` }
        LSB.Append('(');
        { `X` — mnemonic 위치 기록 (1-based, 현재 SB 길이 + 1) }
        if LFoundPos < 0 then
          LFoundPos := LSB.Length + 1;
        LSB.Append(AText[I + 2]);
        { `)` }
        LSB.Append(')');
        Inc(I, 4);
      end
      else
      if AText[I] = '&' then
      begin
        if (I + 1 <= Length(AText)) and (AText[I + 1] = '&') then
        begin
          { `&&` → 리터럴 `&` }
          LSB.Append('&');
          Inc(I, 2);
        end
        else
        if I + 1 <= Length(AText) then
        begin
          { 영문 스타일: `&X` — `&` 제거, `X` 보존.
            한글 `(&X)` 블록이 있으면 위치는 기록하지 않음(한글 우선). }
          if (LFoundPos < 0) and (not LHasKoreanBlock) then
            LFoundPos := LSB.Length + 1;
          LSB.Append(AText[I + 1]);
          Inc(I, 2);
        end
        else
        begin
          { 문자열 끝 `&` — 그냥 복사 }
          LSB.Append('&');
          Inc(I);
        end;
      end
      else
      begin
        LSB.Append(AText[I]);
        Inc(I);
      end;
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;

  if LFoundPos >= 1 then
  begin
    AMnemonicPos := LFoundPos;
    AMnemonicLen := 1;
  end;
end;

{$ENDREGION}

function AppPath: string;
begin
  Result := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
end;

function AppName: string;
begin
  Result := ChangeFileExt(ExtractFileName(ParamStr(0)), '');
end;

{$REGION 'TUtils'}

class function TUtils.GetGUID: string;
var
  LGuid: TGUID;
begin
  CreateGUID(LGuid);
  Result := Format('%.8x%.4x%.4x%.2x%.2x%.2x%.2x%.2x%.2x%.2x%.2x',
    [LGuid.D1, LGuid.D2, LGuid.D3, LGuid.D4[0], LGuid.D4[1], LGuid.D4[2], LGuid.D4[3],
    LGuid.D4[4], LGuid.D4[5], LGuid.D4[6], LGuid.D4[7]]);
end;

function BCryptGenRandom(hAlgorithm: THandle; pbBuffer: PByte; cbBuffer, dwFlags: Cardinal): Integer; stdcall;
  external 'bcrypt.dll';

// 주의: System.Crypt.TCrypt.RandomBytes 와 같은 OS CSPRNG 를 직접 부른다. 난수 한 줄 때문에 System.Crypt 를 물면
//   System.Utils 를 쓰는 모든 앱에 암호 유닛(해시·Base64·libsodium 로더)이 따라온다.
function SecureRandomBytes(ALen: Integer): TBytes;
const
  BCRYPT_USE_SYSTEM_PREFERRED_RNG = $00000002;
begin
  SetLength(Result, ALen);
  if ALen > 0 then
  begin
    var LStatus := BCryptGenRandom(0, @Result[0], Cardinal(ALen), BCRYPT_USE_SYSTEM_PREFERRED_RNG);
    if LStatus <> 0 then
    begin
      raise EOSError.Create(Format(SRandomStrRngFailed, [LStatus]));
    end;
  end;
end;

class function TUtils.RandomStr(const ABaseChars: string; ASize: Integer): string;
begin
  if ASize <= 0 then
  begin
    Exit('');
  end;

  var LCount := Length(ABaseChars);
  if LCount = 0 then
  begin
    raise EArgumentException.Create(SRandomStrCharSetEmpty);
  end;

  // 편향 없는 거부 표본추출을 위한 임계값. [0, LLimit) 범위 밖의 바이트는 버린다.
  // 256 을 LCount 의 배수로 잘라낸 한계값이 LLimit.
  var LLimit := 256 - (256 mod LCount);

  SetLength(Result, ASize);
  var LFilled := 0;
  while LFilled < ASize do
  begin
    // 필요분보다 약간 넉넉히 CSPRNG 바이트 확보(거부분 대비)
    var LBytes := SecureRandomBytes(ASize - LFilled + 8);
    for var I := 0 to High(LBytes) do
    begin
      if LFilled >= ASize then
      begin
        Break;
      end;

      if LBytes[I] >= LLimit then
      begin
        Continue;   // 편향 유발 구간 — 버리고 다음 바이트
      end;

      // Result 는 1-based, ABaseChars 도 1-based
      Result[LFilled + 1] := ABaseChars[(LBytes[I] mod LCount) + 1];
      Inc(LFilled);
    end;
  end;
end;

class function TUtils.CompareStringIncludeNumber(const AStr1, AStr2: string; const AIgnoreCase: Boolean): Integer;
var
  I, J, LStrLen1, LStrLen2: Integer;
  C1, C2: Char;
  LNumStr1, LNumStr2: string;
  LNum1, LNum2: Int64;
begin
  I := 0;
  J := 0;
  LStrLen1 := AStr1.Length;
  LStrLen2 := AStr2.Length;

  while (I < LStrLen1)
   and (J < LStrLen2) do
  begin
    C1 := AStr1.Chars[I];
    C2 := AStr2.Chars[J];

    if C1.IsDigit and C2.IsDigit then
    begin
      LNumStr1 := C1;
      LNumStr2 := C2;

      Inc(I);
      while (I < LStrLen1) do
      begin
        C1 := AStr1.Chars[I];
        if not C1.IsDigit then
          Break;

        LNumStr1 := LNumStr1 + C1;
        Inc(I);
      end;

      Inc(J);
      while (J < LStrLen2) do
      begin
        C2 := AStr2.Chars[J];
        if not C2.IsDigit then
          Break;

        LNumStr2 := LNumStr2 + C2;
        Inc(J);
      end;

      LNum1 := StrToInt64Def(LNumStr1, -1);
      LNum2 := StrToInt64Def(LNumStr2, -1);

      if (LNum1 > LNum2) then
        Exit(1)
      else
      if (LNum1 < LNum2) then
        Exit(-1);
    end
    else
    begin
      if AIgnoreCase then
      begin
        C1 := C1.ToUpper;
        C2 := C2.ToUpper;
      end;

      if (C1 > C2) then
        Exit(1)
      else
      if (C1 < C2) then
        Exit(-1);

      Inc(I);
      Inc(J);
    end;
  end;

  LStrLen1 := LStrLen1 - I;
  LStrLen2 := LStrLen2 - J;

  if (LStrLen1 > LStrLen2) then
    Exit(1)
  else
  if (LStrLen1 < LStrLen2) then
    Exit(-1)
  else
    Exit(0);
end;

class procedure TUtils.BinToHex(ABinBuf: Pointer; ABufSize: Integer; AText: PChar);
const
  XD: array[0..15] of Char = (
    '0', '1', '2', '3', '4', '5', '6', '7',
    '8', '9', 'a', 'b', 'c', 'd', 'e', 'f');
var
  I: Integer;
  PBuffer: PByte;
  PText: PChar;
begin
  PBuffer := ABinBuf;
  PText := AText;
  for I := 0 to ABufSize - 1 do
  begin
    PText[0] := XD[(PBuffer[I] shr 4) and $0f];
    PText[1] := XD[PBuffer[I] and $0f];
    Inc(PText, 2);
  end;
end;

class function TUtils.BinToHex(ABinBuf: Pointer; ABufSize: Integer): string;
begin
  SetLength(Result, ABufSize * 2);
  BinToHex(ABinBuf, ABufSize, PChar(Result));
end;

class function TUtils.BytesToHex(const ABytes: TBytes; AOffset, ACount: Integer): string;
begin
  Result := BinToHex(@ABytes[AOffset], ACount);
end;

class function TUtils.BytesToHex(const ABytes: TBytes): string;
begin
  Result := BytesToHex(ABytes, 0, Length(ABytes));
end;

class function TUtils.HexCharToByte(const AHexChar: Char; out AByte: Byte): Boolean;
begin
  case Ord(AHexChar) of
    Ord('0')..Ord('9'):
      begin
        AByte := (Ord(AHexChar)) and 15;
        Result := True;
      end;
    Ord('A')..Ord('F'), Ord('a')..Ord('f'):
      begin
        AByte := (Ord(AHexChar) + 9) and 15;
        Result := True;
      end;
  else
    Result := False;
  end;
end;

class function TUtils.IsUTF8(const ABuf: Pointer; const ABufSize: Integer): Boolean;

  function _IsUTF8(const P, PEnd: PByte; out AUTF8Size: ShortInt): Boolean;
  var
    I: ShortInt;
  begin
    Result := False;

    // UTF8 은 최대 6바이트
    // 첫 번째 바이트의 상위 비트에 1이 몇 개 있는지가 해당 문자가 차지하는 바이트 수를 나타냄

    if (P^ and $FE) = $FC then // 1111110x 10xxxxxx 10xxxxxx 10xxxxxx 10xxxxxx 10xxxxxx
      AUTF8Size := 6
    else
    if (P^ and $FC) = $F8 then // 111110xx 10xxxxxx 10xxxxxx 10xxxxxx 10xxxxxx
      AUTF8Size := 5
    else
    if (P^ and $F8) = $F0 then // 11110xxx 10xxxxxx 10xxxxxx 10xxxxxx
      AUTF8Size := 4
    else
    if (P^ and $F0) = $E0 then // 1110xxxx 10xxxxxx 10xxxxxx
      AUTF8Size := 3
    else
    if (P^ and $E0) = $C0 then // 110xxxxx 10xxxxxx
      AUTF8Size := 2
    else
      Exit;

    if (P + AUTF8Size > PEnd) then
      Exit;

    for I := 1 to AUTF8Size - 1 do
      if (P[I] and $C0 <> $80) then
        Exit;

    Result := True;
  end;

var
  P, PEnd: PByte;
  LUTF8Size: ShortInt;
begin
  P := ABuf;
  PEnd := P + ABufSize;

  while (P < PEnd) do
  begin
    // $00 - $7F
    if P^ and $80 = 0 then
      Inc(P)
    else
    if _IsUTF8(P, PEnd, LUTF8Size) then
      Inc(P, LUTF8Size)
    else
      Exit(False);
  end;

  Result := True;
end;

class function TUtils.GetBufEncoding(const ABuf: Pointer; const ABufSize: Integer;
  var AEncoding: TEncoding; const ADefaultEncoding: TEncoding): Integer;

  function ContainsPreamble(const APreamble: TBytes; out APreambleSize: Integer): Boolean;
  begin
    APreambleSize := 0;
    if (Length(APreamble) <= 0) or (ABufSize < Length(APreamble)) then
      Exit(False);

    Result := CompareMem(ABuf, @APreamble[0], Length(APreamble));

    if Result then
      APreambleSize := Length(APreamble);
  end;

begin
  Result := 0;

  if (AEncoding = nil) then
  begin
    if ContainsPreamble(TEncoding.UTF8.GetPreamble, Result) then
      AEncoding := TEncoding.UTF8
    else
    if ContainsPreamble(TEncoding.Unicode.GetPreamble, Result) then
      AEncoding := TEncoding.Unicode
    else
    if ContainsPreamble(TEncoding.BigEndianUnicode.GetPreamble, Result) then
      AEncoding := TEncoding.BigEndianUnicode
    else
    if IsUTF8(ABuf, ABufSize) then
      AEncoding := TEncoding.UTF8
    else
    begin
      if (ADefaultEncoding <> nil) then
        AEncoding := ADefaultEncoding
      else
        AEncoding := TEncoding.Default;
      ContainsPreamble(AEncoding.GetPreamble, Result);
    end;
  end
  else
  begin
    ContainsPreamble(AEncoding.GetPreamble, Result);
  end;
end;

class function TUtils.GetString(const AStrBuf: PByte; ABufSize: Integer; const AEncoding: TEncoding): string;
var
  LEncoding: TEncoding;
  LBomLen: Integer;
begin
  if (AStrBuf = nil) or (ABufSize <= 0) then
    Exit('');

  LEncoding := AEncoding;
  LBomLen := TUtils.GetBufEncoding(AStrBuf, ABufSize, LEncoding, TEncoding.Default);

  { TEncoding.GetString 은 PByte 오버로드가 없으므로 TBytes 로 복사 후 디코드.
    POINTERMATH 비의존(NativeUInt 캐스트). }
  var LLen := ABufSize - LBomLen;
  if LLen <= 0 then
    Exit('');

  var LBytes: TBytes;
  SetLength(LBytes, LLen);
  Move(PByte(NativeUInt(AStrBuf) + NativeUInt(LBomLen))^, LBytes[0], LLen);
  Result := LEncoding.GetString(LBytes);
end;

class function TUtils.GetString(const AStrBytes: TBytes; AIndex, ACount: Integer; const AEncoding: TEncoding): string;
begin
  if (AStrBytes = nil) or (ACount <= 0) then
    Result := ''
  else
    Result := GetString(PByte(NativeUInt(PByte(AStrBytes)) + NativeUInt(AIndex)), ACount, AEncoding);
end;

class function TUtils.GetString(const AStrBytes: TBytes; const AEncoding: TEncoding): string;
begin
  Result := GetString(AStrBytes, 0, Length(AStrBytes), AEncoding);
end;

class function TUtils.GetString(const AStrStream: TStream; const AEncoding: TEncoding): string;
var
  LBuf: TBytes;
  LBufSize: Integer;
  P: PByte;
begin
  if (AStrStream = nil) or (AStrStream.Size <= 0) then
    Exit('');

  if (AStrStream is TCustomMemoryStream) then
  begin
    P := (AStrStream as TCustomMemoryStream).Memory;
    LBufSize := AStrStream.Size;
  end
  else
  begin
    AStrStream.Position := 0;
    LBufSize := AStrStream.Size;
    SetLength(LBuf, LBufSize);
    AStrStream.ReadBuffer(LBuf, LBufSize);
    P := Pointer(LBuf);
  end;

  Result := GetString(P, LBufSize, AEncoding);
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  UtilsResStrings: array[0..6] of TResStringItem;

initialization
  UtilsResStrings[0].Res := @SRandomStrCharSetEmpty; UtilsResStrings[0].Name := 'SRandomStrCharSetEmpty';
  UtilsResStrings[1].Res := @SRandomStrRngFailed; UtilsResStrings[1].Name := 'SRandomStrRngFailed';
  UtilsResStrings[2].Res := @SShellExecOK; UtilsResStrings[2].Name := 'SShellExecOK';
  UtilsResStrings[3].Res := @SShellExecEmptyTarget; UtilsResStrings[3].Name := 'SShellExecEmptyTarget';
  UtilsResStrings[4].Res := @SShellExecVirtualFolder; UtilsResStrings[4].Name := 'SShellExecVirtualFolder';
  UtilsResStrings[5].Res := @SShellExecFailed; UtilsResStrings[5].Name := 'SShellExecFailed';
  UtilsResStrings[6].Res := @SUtilsShellExecuteCodeFormat; UtilsResStrings[6].Name := 'SUtilsShellExecuteCodeFormat';
  SCRegisterResStrings('System.Utils', UtilsResStrings);

finalization
  SCUnregisterResStrings(UtilsResStrings);

end.
