/// <summary>
///   확장자 연결(파일 형식 등록·해제) — 「탐색기에서 더블클릭하면 이 앱으로 열기」.
/// </summary>
/// <remarks>
///   주의: <b>HKCU 에만 쓴다</b>(<c>HKEY_CURRENT_USER\Software\Classes</c>). HKLM 은 관리자
///   권한이 필요해 앱을 승격시켜야 하는데, 문서 편집기를 관리자로 돌리면 탐색기에서
///   끌어다 놓는 것이 <b>막힌다</b>(권한이 다른 프로세스 사이의 드롭은 차단된다).
///   HKCU 는 권한이 필요 없고 그 사용자에게만 적용돼 남의 설정을 건드리지 않는다.
///
///   주의: <b>시작할 때 말없이 등록하지 않는다.</b> 파일 연결은 <b>사용자가 다른 앱에 준</b>
///   것일 수 있고, 실행마다 되찾아 오는 프로그램은 그것 자체가 행패다. 설정 창에서
///   <b>사용자가 켤 때만</b> 등록한다.
///
///   주의: <b>해제는 우리 것만 지운다.</b> 이전에 어떤 앱이 갖고 있었는지는 기록해 두지 않으므로
///   되돌려 줄 수 없다 — 우리 ProgID 를 지우면 HKLM 의 기본값(있으면)이 다시 드러난다.
///
///   주의: <b>등록했다고 열리는 것은 아니다.</b> 사용자가 탐색기의 「연결 프로그램」에서 고른 앱(<c>UserChoice</c>)이
///   <c>Software\Classes</c> 의 등록을 이긴다. 그 선택은 Windows 가 보호하는 사용자의 것이라 여기서 고치지 않는다.
///   그 선택이 없어도 <c>FileExts\&lt;확장자&gt;\OpenWithProgids</c> 에 다른 앱이 남아 있으면 Windows 는 등록을 쓰지 않고
///   어느 앱인지 묻는다. 지금 어떤지는 <see cref="TFileAssoc.State"/> 로 보고, 바꾸는 것은 사용자가 탐색기에서 한다.
///
///   <para>주의: <b>왜 라이브러리에 있는가</b>: 이 코드에는 앱 고유의 것이 <b>하나도 없다</b> —
///   확장자·ProgID·표시 이름·아이콘 번호 넷만 다르고 나머지(레지스트리 자리, 우리 것일 때만
///   지우기, 셸 통지)는 전부 같다. 앱마다 베끼면 그중 하나가 <c>SHChangeNotify</c> 를
///   빠뜨리는 날이 오고, 그때 증상은 「등록은 됐는데 탐색기가 모른다」로 나타난다.</para>
///
///   <para>주의: <b>URL 프로토콜도 여기 있다</b>(<see cref="TUrlProtocol"/>) — <c>HKCU\Software\Classes\&lt;스킴&gt;</c> 에
///   <c>URL Protocol</c> 값과 열기 명령을 쓰는 것은 확장자 연결과 같은 자리·같은 규칙(HKCU 만, 사용자가 켤 때만,
///   우리 것만 지우기)이다. 앱마다 베끼지 않는다.</para>
/// </remarks>
unit System.FileAssoc;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>연결할 파일 형식 하나 — 앱마다 다른 <b>넷</b>이 전부 여기 있다.</summary>
  TFileAssocSpec = record
    /// <summary>확장자. <b>점을 포함</b>한다(예: <c>'.md'</c>).</summary>
    Extension: string;
    /// <summary>ProgID. <b>회사·제품·버전</b>을 담아 남의 것과 겹치지 않게 한다(MS 권고).
    ///   예: <c>'LumiMD.Document.1'</c>.</summary>
    ProgId: string;
    /// <summary>탐색기의 「형식」 칸에 보일 이름(예: <c>'마크다운 문서'</c>).</summary>
    TypeName: string;
    /// <summary>실행 파일 안의 아이콘 번호. 보통 0(첫 아이콘).</summary>
    IconIndex: Integer;

    /// <summary>명세 하나를 만든다.</summary>
    /// <param name="AExtension">점을 포함한 확장자. 점이 없으면 붙여 준다.</param>
    /// <param name="AProgId">ProgID.</param>
    /// <param name="ATypeName">표시 이름.</param>
    /// <param name="AIconIndex">아이콘 번호(기본 0).</param>
    class function Make(const AExtension, AProgId, ATypeName: string;
      AIconIndex: Integer = 0): TFileAssocSpec; static;
  end;

  /// <summary>그 확장자가 지금 이 실행 파일로 열리나.</summary>
  TFileAssocState = (
    /// <summary>이 실행 파일은 등록돼 있지 않고, 이 실행 파일로 열리지도 않는다.</summary>
    fasNone,
    /// <summary>등록은 돼 있는데 이 실행 파일로 열리지 않는다. 다른 앱(사용자가 「연결 프로그램」에서 고른 앱 등)으로 열리거나,
    ///   다룰 앱이 여럿이라 Windows 가 고르라고 묻는다 — 예전에 「연결 프로그램」이 남긴 <c>xxx_auto_file</c> 이 있을 때다.</summary>
    fasOverridden,
    /// <summary>이 실행 파일로 열린다.</summary>
    fasThisExe
  );

  /// <summary>확장자 연결을 등록·해제한다. 상태를 갖지 않는다.</summary>
  TFileAssoc = record
  strict private
    /// <summary>지금 실행 중인 파일의 전체 경로.</summary>
    class function ExePath: string; static;
    /// <summary>Windows 가 이 확장자에 쓰는 것(<c>AssocQueryString</c>). 없으면 빈 값.</summary>
    class function Query(const AExtension: string; AWhat: Integer): string; static;
    /// <summary><c>Software\Classes</c> 에 이 실행 파일을 여는 우리 등록이 있나.</summary>
    /// <param name="ASpec">볼 명세.</param>
    /// <param name="AUserOnly">현재 사용자 것만 본다. 아니면 모든 사용자 것(설치 파일이 쓴다)도 본다.</param>
    class function HasOurs(const ASpec: TFileAssocSpec; AUserOnly: Boolean): Boolean; static;
  public
    /// <summary>Windows 가 이 확장자를 여는 실행 파일. 사용자의 선택까지 반영한 결과다. 없으면 빈 값.</summary>
    /// <param name="AExtension">점을 포함한 확장자.</param>
    class function CurrentExe(const AExtension: string): string; static;
    /// <summary>Windows 가 이 확장자에 쓰는 ProgID. 없으면 빈 값.</summary>
    /// <param name="AExtension">점을 포함한 확장자.</param>
    class function CurrentProgId(const AExtension: string): string; static;
    /// <summary>본 것들로 상태를 정한다.</summary>
    /// <param name="ARegistered">우리 등록이 있나.</param>
    /// <param name="ACurrentExe">Windows 가 이 확장자를 여는 실행 파일.</param>
    /// <param name="AThisExe">이 실행 파일.</param>
    class function StateOf(ARegistered: Boolean; const ACurrentExe, AThisExe: string): TFileAssocState; static;
    /// <summary>지금 상태 — Windows 가 정말 쓰는 앱을 본다.</summary>
    /// <param name="ASpec">볼 명세.</param>
    class function State(const ASpec: TFileAssocSpec): TFileAssocState; static;

    /// <summary>이 확장자가 <b>정말 이 실행 파일로</b> 열리는가(<see cref="State"/> 가 <c>fasThisExe</c>).</summary>
    /// <param name="ASpec">확인할 명세.</param>
    /// <returns>이 실행 파일로 열리면 <c>True</c>. 등록만 있고 열리지 않으면 <c>False</c>.</returns>
    /// <remarks>
    ///   주의: <b>ProgID 가 우리 것인지만 보지 않는다</b> — 실행 파일 경로까지 견준다.
    ///   앱을 다른 폴더로 옮기거나 새로 설치하면 ProgID 는 그대로인데 명령줄이 <b>없는
    ///   경로</b>를 가리켜, 더블클릭이 조용히 실패한다. 그때는 「연결 안 됨」으로 봐야
    ///   다시 등록할 기회가 생긴다.
    /// </remarks>
    class function IsRegistered(const ASpec: TFileAssocSpec): Boolean; static;

    /// <summary>확장자를 이 실행 파일에 연결한다(현재 사용자).</summary>
    /// <param name="ASpec">등록할 명세.</param>
    /// <remarks>「연결 프로그램」 목록에도 나오게 <c>OpenWithProgids</c> 에 ProgID 를 더한다. 사용자가 다른 앱을 골라
    ///   두었으면 등록한 뒤에도 <see cref="State"/> 는 <c>fasOverridden</c> 이다.</remarks>
    /// <exception cref="Exception">레지스트리에 쓸 수 없으면 발생.</exception>
    class procedure Register(const ASpec: TFileAssocSpec); static;

    /// <summary>연결을 해제한다 — <b>우리 것만</b> 지운다. 다른 앱이 이기고 있어도 우리 등록은 지운다. 등록할 때 덮은 앱이
    ///   아직 있으면 그 앱으로 되돌린다.</summary>
    /// <param name="ASpec">해제할 명세.</param>
    class procedure Unregister(const ASpec: TFileAssocSpec); static;

    /// <summary>원하는 상태로 맞춘다 — 이미 그 상태면 <b>아무것도 하지 않는다</b>.</summary>
    /// <param name="ASpec">대상 명세.</param>
    /// <param name="AWanted">연결하고 싶으면 <c>True</c>.</param>
    /// <returns>우리 등록이 <paramref name="AWanted"/> 대로면 <c>True</c>. 바꾸다
    ///   실패했으면 <c>False</c>(예외는 밖으로 내보내지 않는다). 등록해도 다른 앱이 이길 수 있으니
    ///   실제로 열리는지는 <see cref="State"/> 로 본다.</returns>
    /// <remarks>
    ///   주의: <b>설정 창이 쓰는 입구</b>다. 창이 닫히는 흐름 안에서 불리므로 예외를 올리면
    ///   <b>다른 설정까지 반영되지 않은 것처럼</b> 보인다 — 여기서 잡아 로그에 남기고
    ///   실패를 <c>False</c> 로만 알린다.
    ///   <para>주의: <b>바뀌지 않았으면 레지스트리를 건드리지 않는다</b> — 설정 창을 열고 확인만
    ///   눌러도 셸 통지가 나가면 탐색기가 괜히 갱신된다.</para>
    /// </remarks>
    class function Apply(const ASpec: TFileAssocSpec; AWanted: Boolean): Boolean; static;
  end;

  /// <summary>등록할 URL 프로토콜 하나 — <c>스킴://…</c> 링크를 이 앱으로.</summary>
  TUrlProtocolSpec = record
    /// <summary>레지스트리 기본값(예: <c>'URL:LumiMD'</c>). 「URL:」로 시작하는 것이 관례다.</summary>
    DisplayName: string;
    /// <summary>실행 파일 안의 아이콘 번호. 보통 0(첫 아이콘).</summary>
    IconIndex: Integer;
    /// <summary>스킴 — 소문자, <c>:</c> 없이(예: <c>'lumimd'</c>).</summary>
    Scheme: string;
    /// <summary><c>"%1"</c> 앞에 붙일 전용 스위치(예: <c>'--uri'</c>). 주의: 앱이 바로 다음 인자 하나만 URI 로 받게 한다.</summary>
    Switch: string;

    /// <summary>명세 하나를 만든다.</summary>
    /// <param name="AScheme">스킴(소문자로 바꾼다).</param>
    /// <param name="ADisplayName">레지스트리 기본값.</param>
    /// <param name="ASwitch">전용 스위치.</param>
    /// <param name="AIconIndex">아이콘 번호(기본 0).</param>
    class function Make(const AScheme, ADisplayName, ASwitch: string; AIconIndex: Integer = 0): TUrlProtocolSpec; static;
  end;

  /// <summary>받은 링크 하나 — <c>스킴://경로?이름=값#조각</c> 을 푼 것.</summary>
  /// <remarks>주의: <b>밖에서 온 값이다</b> — 아무 웹 페이지나 이 앱의 링크를 열 수 있다. 값은 입력으로만 다루고,
  ///   묻지 않고 지우거나 보내는 일에 쓰지 않는다.</remarks>
  TUrlLink = record
    /// <summary>스킴(소문자).</summary>
    Scheme: string;
    /// <summary>경로의 조각들, 퍼센트 부호화를 푼 것. <c>app://open/환자/12</c> 는 <c>open</c>, <c>환자</c>, <c>12</c>.
    ///   호스트 자리도 첫 조각이다. 빈 조각은 없다(브라우저가 끝에 <c>/</c> 를 붙이기도 한다).</summary>
    Segments: TArray<string>;
    /// <summary><c>#</c> 뒤.</summary>
    Fragment: string;
    /// <summary><c>?</c> 뒤의 이름과 값, 온 순서대로.</summary>
    Params: TArray<TPair<string, string>>;

    /// <summary>조각들을 <c>/</c> 로 이은 것.</summary>
    function Path: string;
    /// <summary>이름의 첫 값(대소문자 무시). 없으면 <paramref name="ADefault"/>.</summary>
    /// <param name="AName">이름.</param>
    /// <param name="ADefault">없을 때의 값.</param>
    function Value(const AName: string; const ADefault: string = ''): string;
    /// <summary>링크를 푼다. <c>스킴://…</c> 과 <c>스킴:…</c> 둘 다 받는다.</summary>
    /// <param name="AUri">받은 그대로의 링크.</param>
    /// <param name="ALink">푼 것.</param>
    /// <returns>스킴이 없거나 퍼센트 부호화가 깨졌으면 False.</returns>
    class function TryParse(const AUri: string; out ALink: TUrlLink): Boolean; static;
  end;

  /// <summary>그 스킴이 지금 누구에게 등록돼 있나.</summary>
  TUrlProtocolState = (
    /// <summary>아무에게도.</summary>
    upsNone,
    /// <summary>지금 이 실행 파일에.</summary>
    upsThisExe,
    /// <summary>다른 실행 파일(다른 위치의 같은 앱 포함)에.</summary>
    upsOtherExe
  );

  /// <summary>URL 프로토콜을 등록·해제한다(현재 사용자). 상태를 갖지 않는다.</summary>
  TUrlProtocol = record
  public
    /// <summary>명령줄의 첫 토큰(실행 파일) — 따옴표로 싸였으면 벗긴다. 비면 빈 값.</summary>
    /// <param name="ACommand">레지스트리의 열기 명령 원문.</param>
    class function  CommandExe(const ACommand: string): string; static;
    /// <summary>등록된 열기 명령의 실행 파일. 등록이 없으면 빈 값.</summary>
    /// <param name="ASpec">볼 명세.</param>
    class function  RegisteredExe(const ASpec: TUrlProtocolSpec): string; static;
    /// <summary>지금 상태.</summary>
    /// <param name="ASpec">볼 명세.</param>
    /// <remarks>주의: <b>실행 파일까지 견준다</b> — 포터블 사본이 여럿이거나 폴더를 옮기면 스킴은 있는데 명령이 다른
    ///   (또는 없는) 경로를 가리킨다. 그때 「등록됨」으로 보면 다시 등록할 기회가 사라진다.</remarks>
    class function  State(const ASpec: TUrlProtocolSpec): TUrlProtocolState; static;
    /// <summary>이 실행 파일로 등록한다 — 다른 것이 등록돼 있으면 덮는다(사용자가 켠 것이다).</summary>
    /// <param name="ASpec">등록할 명세.</param>
    /// <exception cref="Exception">레지스트리에 쓸 수 없으면 발생.</exception>
    class procedure Register(const ASpec: TUrlProtocolSpec); static;
    /// <summary>해제한다 — <b>이 실행 파일일 때만</b> 지운다.</summary>
    /// <param name="ASpec">해제할 명세.</param>
    class procedure Unregister(const ASpec: TUrlProtocolSpec); static;
    /// <summary>원하는 상태로 맞춘다 — 이미 그 상태면 아무것도 하지 않는다. 예외를 내보내지 않는다.</summary>
    /// <param name="ASpec">대상 명세.</param>
    /// <param name="AWanted">등록하고 싶으면 <c>True</c>.</param>
    /// <returns>지금 상태가 원하는 것과 같으면 True. 바꾸다 실패했으면 False(로그만).</returns>
    class function  Apply(const ASpec: TUrlProtocolSpec; AWanted: Boolean): Boolean; static;
    /// <summary>인자들에서 이 앱이 받은 링크를 찾는다 — 전용 스위치 <b>바로 다음</b> 인자 하나만 본다(스위치가 비었으면
    ///   그 스킴으로 시작하는 첫 인자).</summary>
    /// <param name="ASpec">등록한 명세.</param>
    /// <param name="AArgs">명령줄 인자들. 이미 떠 있는 앱이면 <c>Application.OnSecondInstance</c> 가 준 것.</param>
    /// <param name="ALink">찾은 링크.</param>
    /// <returns>이 스킴의 링크가 있으면 True.</returns>
    class function  FindLink(const ASpec: TUrlProtocolSpec; const AArgs: TArray<string>; out ALink: TUrlLink): Boolean; overload; static;
    /// <summary>이 실행의 명령줄에서 찾는다.</summary>
    class function  FindLink(const ASpec: TUrlProtocolSpec; out ALink: TUrlLink): Boolean; overload; static;
  end;

resourcestring
  SFileAssocExtProgIdEmpty = '확장자와 ProgID 는 비울 수 없습니다.';
  SFileAssocRegistryWriteFailedOpenCommand = '레지스트리에 쓸 수 없습니다(열기 명령)';
  SFileAssocChangeFailed = '파일 연결 변경 실패: %s (%s: %s)';
  SFileAssocRegistryWriteFailedFormat = '레지스트리에 쓸 수 없습니다: %s';
  SFileAssocUrlProtocolChangeFailed = 'URL 프로토콜 변경 실패: %s (%s: %s)';

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.ShlObj,        { SHChangeNotify · SHCNE_ASSOCCHANGED — 셸 캐시를 갱신한다 }
  Win32.UI.Shell,       { AssocQueryString — Windows 가 정말 쓰는 연결 }
  System.Classes,
  System.Win.Registry,
  System.IOUtils,
  System.NetEncoding,
  System.Log,
  System.Lang;
{$ENDREGION}

const
  { 확장자·ProgID 키는 HKCU\Software\Classes 아래에 둔다. }
  CClassesKey = 'Software\Classes';
  { 확장자 키 아래: 「연결 프로그램」 목록에 나올 ProgID 들(값 이름이 ProgID, 값은 비어 있다). }
  COpenWithKey = '\OpenWithProgids';
  { 우리 ProgID 키의 값: 등록하면서 덮은 앱의 ProgID. 해제할 때 되돌린다(lumi.iss 도 같은 이름을 쓴다). }
  CReplacedValue = 'ReplacedProgId';

  LOG_TAG = 'ASSOC';

{$REGION 'TFileAssocSpec'}

class function TFileAssocSpec.Make(const AExtension, AProgId, ATypeName: string;
  AIconIndex: Integer): TFileAssocSpec;
begin
  Result.Extension := AExtension;

  { 주의: 점을 빠뜨리기 쉽다 — '.md' 와 'md' 는 레지스트리에서 <b>다른 키</b>이고, 점 없이 쓰면
    아무 일도 일어나지 않은 것처럼 보인다. 여기서 한 번 바로잡는다. }
  if (Result.Extension <> '') and not Result.Extension.StartsWith('.') then
  begin
    Result.Extension := '.' + Result.Extension;
  end;

  Result.ProgId := AProgId;
  Result.TypeName := ATypeName;
  Result.IconIndex := AIconIndex;
end;

{$ENDREGION}

{$REGION 'TFileAssoc'}

class function TFileAssoc.ExePath: string;
begin
  Result := ParamStr(0);
end;

class function TFileAssoc.Query(const AExtension: string; AWhat: Integer): string;
begin
  Result := '';

  if AExtension = '' then
  begin
    Exit;
  end;

  { 주의: 동사(pszExtra)는 nil 이다 — 빈 문자열을 주면 「이름이 빈 동사」를 찾아 늘 없다고 답한다.
    모르는 확장자는 「Unknown」(앱 고르기 창) 대신 없다고 답하게 한다. }
  var LFlags := ASSOCF_INIT_IGNOREUNKNOWN or ASSOCF_NOTRUNCATE;
  var LSize: Cardinal := 0;

  if Failed(AssocQueryStringW(LFlags, AWhat, PWideChar(AExtension), nil, nil, @LSize)) or (LSize < 2) then
  begin
    Exit;
  end;

  var LBuffer: TArray<WideChar>;
  SetLength(LBuffer, LSize + 1);

  if AssocQueryStringW(LFlags, AWhat, PWideChar(AExtension), nil, PWideChar(@LBuffer[0]), @LSize) = S_OK then
  begin
    Result := PWideChar(@LBuffer[0]);
  end;
end;

class function TFileAssoc.CurrentExe(const AExtension: string): string;
begin
  Result := Query(AExtension, ASSOCSTR_EXECUTABLE);
end;

class function TFileAssoc.CurrentProgId(const AExtension: string): string;
begin
  Result := Query(AExtension, ASSOCSTR_PROGID);
end;

class function TFileAssoc.HasOurs(const ASpec: TFileAssocSpec; AUserOnly: Boolean): Boolean;
begin
  Result := False;

  if (ASpec.Extension = '') or (ASpec.ProgId = '') then
  begin
    Exit;
  end;

  for var LRoot in [HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE] do
  begin
    if AUserOnly and (LRoot <> HKEY_CURRENT_USER) then
    begin
      Break;
    end;

    var LReg := TRegistry.Create(KEY_READ);
    try
      LReg.RootKey := LRoot;

      { 주의: 명령줄이 <b>지금 이 실행 파일</b>을 가리키는지까지 본다(위 설명 참고). }
      if not LReg.OpenKeyReadOnly(CClassesKey + '\' + ASpec.ProgId + '\shell\open\command') then
      begin
        Continue;
      end;

      var LCommand := LReg.ReadString('');
      LReg.CloseKey;

      if not SameText(TUrlProtocol.CommandExe(LCommand), ExePath) then
      begin
        Continue;
      end;

      if LReg.OpenKeyReadOnly(CClassesKey + '\' + ASpec.Extension) then
      begin
        Result := SameText(LReg.ReadString(''), ASpec.ProgId);
        LReg.CloseKey;
      end;

      if not Result and LReg.OpenKeyReadOnly(CClassesKey + '\' + ASpec.Extension + COpenWithKey) then
      begin
        Result := LReg.ValueExists(ASpec.ProgId);
        LReg.CloseKey;
      end;
    finally
      LReg.Free;
    end;

    if Result then
    begin
      Exit;
    end;
  end;
end;

class function TFileAssoc.StateOf(ARegistered: Boolean; const ACurrentExe, AThisExe: string): TFileAssocState;
begin
  if (ACurrentExe <> '') and SameText(ACurrentExe, AThisExe) then
  begin
    Exit(fasThisExe);
  end;

  Result := if ARegistered then fasOverridden else fasNone;
end;

class function TFileAssoc.State(const ASpec: TFileAssocSpec): TFileAssocState;
begin
  Result := StateOf(HasOurs(ASpec, False), CurrentExe(ASpec.Extension), ExePath);
end;

class function TFileAssoc.IsRegistered(const ASpec: TFileAssocSpec): Boolean;
begin
  Result := State(ASpec) = fasThisExe;
end;

{ 그 ProgID 를 가진 앱이 아직 있나(그 사이 제거된 앱으로 되돌리지 않는다). }
function IsProgId(const AName: string): Boolean;
begin
  var LReg := TRegistry.Create(KEY_READ);
  try
    LReg.RootKey := HKEY_CLASSES_ROOT;
    Result := LReg.KeyExists(AName);
  finally
    LReg.Free;
  end;
end;

class procedure TFileAssoc.Register(const ASpec: TFileAssocSpec);
begin
  if (ASpec.Extension = '') or (ASpec.ProgId = '') then
  begin
    raise Exception.Create(SRes(@SFileAssocExtProgIdEmpty));
  end;

  var LExe := ExePath;
  var LProgIdKey := CClassesKey + '\' + ASpec.ProgId;

  var LReg := TRegistry.Create(KEY_ALL_ACCESS);
  try
    LReg.RootKey := HKEY_CURRENT_USER;

    { ── 확장자 → ProgID ── }
    if not LReg.OpenKey(CClassesKey + '\' + ASpec.Extension, True) then
    begin
      raise Exception.Create(Format(SRes(@SFileAssocRegistryWriteFailedFormat), [ASpec.Extension]));
    end;

    var LReplaced := LReg.ReadString('');
    LReg.WriteString('', ASpec.ProgId);
    LReg.CloseKey;

    { ── 「연결 프로그램」 목록 ── }
    if LReg.OpenKey(CClassesKey + '\' + ASpec.Extension + COpenWithKey, True) then
    begin
      LReg.WriteString(ASpec.ProgId, '');
      LReg.CloseKey;
    end;

    { ── ProgID: 표시 이름 ── }
    if not LReg.OpenKey(LProgIdKey, True) then
    begin
      raise Exception.Create(Format(SRes(@SFileAssocRegistryWriteFailedFormat), [ASpec.ProgId]));
    end;

    LReg.WriteString('', ASpec.TypeName);

    { 다시 등록하는 것이면(이미 우리 것) 처음 적은 것을 둔다 }
    if not SameText(LReplaced, ASpec.ProgId) then
    begin
      if LReplaced <> '' then
      begin
        LReg.WriteString(CReplacedValue, LReplaced);
      end
      else if LReg.ValueExists(CReplacedValue) then
      begin
        LReg.DeleteValue(CReplacedValue);
      end;
    end;

    LReg.CloseKey;

    { ── 아이콘 ── }
    if LReg.OpenKey(LProgIdKey + '\DefaultIcon', True) then
    begin
      LReg.WriteString('', Format('"%s",%d', [LExe, ASpec.IconIndex]));
      LReg.CloseKey;
    end;

    { ── 열기 명령 ──
      주의: <b>"%1" 를 인용부호로 감싼다.</b> 감싸지 않으면 공백이 든 경로가 여러 인자로
      쪼개져 앱이 「없는 파일」을 열려 한다 — 한국어 폴더 이름에 공백이 흔하다. }
    if not LReg.OpenKey(LProgIdKey + '\shell\open\command', True) then
    begin
      raise Exception.Create(SRes(@SFileAssocRegistryWriteFailedOpenCommand));
    end;

    LReg.WriteString('', Format('"%s" "%%1"', [LExe]));
    LReg.CloseKey;

    { ── 이 앱이 이 형식을 다룬다고 알린다(기본 앱 목록에 나타나게) ── }
    if LReg.OpenKey(CClassesKey + '\Applications\' + TPath.GetFileName(LExe)
      + '\SupportedTypes', True) then
    begin
      LReg.WriteString(ASpec.Extension, '');
      LReg.CloseKey;
    end;
  finally
    LReg.Free;
  end;

  { 주의: <b>셸에 알린다.</b> 이것을 부르지 않으면 탐색기가 옛 연결을 캐시한 채로 남아
    <b>다시 로그인할 때까지</b> 아이콘도 더블클릭도 바뀌지 않는다 — 등록은 됐는데
    안 된 것처럼 보인다. }
  SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nil, nil);
end;

class procedure TFileAssoc.Unregister(const ASpec: TFileAssocSpec);
begin
  if (ASpec.Extension = '') or (ASpec.ProgId = '') then
  begin
    Exit;
  end;

  var LExtKey := CClassesKey + '\' + ASpec.Extension;
  var LAppKey := CClassesKey + '\Applications\' + TPath.GetFileName(ExePath);

  var LReg := TRegistry.Create(KEY_ALL_ACCESS);
  try
    LReg.RootKey := HKEY_CURRENT_USER;

    { 주의: 값이 하나도 없고 아래 키도 없을 때만 지운다 — 다른 앱이 같은 키에 둔 OpenWithProgids·ShellNew 등이
      함께 사라지지 않게. }
    var DeleteKeyIfEmpty: TProc<string> := procedure(AKey: string)
      begin
        if not LReg.OpenKey(AKey, False) then
        begin
          Exit;
        end;

        var LNames := TStringList.Create;
        try
          LReg.GetValueNames(LNames);
          var LEmpty := (LNames.Count = 0) and not LReg.HasSubKeys;
          LReg.CloseKey;

          if LEmpty then
          begin
            LReg.DeleteKey(AKey);
          end;
        finally
          LNames.Free;
        end;
      end;

    { 주의: 확장자의 기본값은 <b>우리 ProgID 일 때만</b> 지운다 — 그 사이 남이 가져갔으면 그것을
      뺏어 오는 셈이 된다. }
    var LReplaced := '';

    if LReg.OpenKeyReadOnly(CClassesKey + '\' + ASpec.ProgId) then
    begin
      LReplaced := LReg.ReadString(CReplacedValue);
      LReg.CloseKey;
    end;

    if (LReplaced <> '') and not IsProgId(LReplaced) then
    begin
      LReplaced := '';
    end;

    if LReg.OpenKey(LExtKey, False) then
    begin
      if SameText(LReg.ReadString(''), ASpec.ProgId) then
      begin
        { 덮었던 앱이 아직 있으면 그 앱에 돌려준다 }
        if LReplaced <> '' then
        begin
          LReg.WriteString('', LReplaced);
        end
        else
        begin
          LReg.DeleteValue('');
        end;
      end;

      LReg.CloseKey;
    end;

    if LReg.OpenKey(LExtKey + COpenWithKey, False) then
    begin
      if LReg.ValueExists(ASpec.ProgId) then
      begin
        LReg.DeleteValue(ASpec.ProgId);
      end;

      LReg.CloseKey;
      DeleteKeyIfEmpty(LExtKey + COpenWithKey);
    end;

    DeleteKeyIfEmpty(LExtKey);

    if LReg.OpenKey(LAppKey + '\SupportedTypes', False) then
    begin
      if LReg.ValueExists(ASpec.Extension) then
      begin
        LReg.DeleteValue(ASpec.Extension);
      end;

      LReg.CloseKey;
      DeleteKeyIfEmpty(LAppKey + '\SupportedTypes');
      DeleteKeyIfEmpty(LAppKey);
    end;

    LReg.DeleteKey(CClassesKey + '\' + ASpec.ProgId);
  finally
    LReg.Free;
  end;

  SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nil, nil);
end;

class function TFileAssoc.Apply(const ASpec: TFileAssocSpec; AWanted: Boolean): Boolean;
begin
  { 주의: <b>끌 때는 실제로 열리는지가 아니라 우리 등록이 있는지</b>를 본다 — 다른 앱이 이기고 있어도 우리 등록은 지워야
    한다. 켤 때는 둘 다 본다 — 우리 등록 없이 이 실행 파일로 열리기도 한다(사용자가 실행 파일을 직접 고른 때). }
  var LOurs := HasOurs(ASpec, True);

  if (AWanted and LOurs and (State(ASpec) = fasThisExe)) or (not AWanted and not LOurs) then
  begin
    Exit(True);
  end;

  try
    if AWanted then
    begin
      Register(ASpec);
    end
    else
    begin
      Unregister(ASpec);
    end;

    Result := True;
  except
    on E: Exception do
    begin
      TLog.Instance.Error(SRes(@SFileAssocChangeFailed, [ASpec.Extension, E.ClassName, E.Message]), LOG_TAG);

      Result := False;
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TUrlProtocolSpec'}

class function TUrlProtocolSpec.Make(const AScheme, ADisplayName, ASwitch: string;
  AIconIndex: Integer): TUrlProtocolSpec;
begin
  Result.Scheme := AScheme.ToLower;
  Result.DisplayName := ADisplayName;
  Result.Switch := ASwitch;
  Result.IconIndex := AIconIndex;
end;

{$ENDREGION}

{$REGION 'TUrlLink'}

function TUrlLink.Path: string;
begin
  Result := string.Join('/', Segments);
end;

function TUrlLink.Value(const AName, ADefault: string): string;
begin
  for var LParam in Params do
  begin
    if SameText(LParam.Key, AName) then
    begin
      Exit(LParam.Value);
    end;
  end;

  Result := ADefault;
end;

{ RFC 3986 의 스킴: 글자로 시작하고 글자·숫자·+·-·. 만 }
function IsScheme(const AText: string): Boolean;
begin
  Result := (AText <> '') and CharInSet(AText[1], ['a'..'z', 'A'..'Z']);

  for var LChar in AText do
  begin
    Result := Result and CharInSet(LChar, ['a'..'z', 'A'..'Z', '0'..'9', '+', '-', '.']);
  end;
end;

{ % 다음은 반드시 16진수 둘이다 — 깨진 링크를 반쯤 풀어 넘기지 않는다. }
function TryUriDecode(const AText: string; APlusAsSpace: Boolean; out AValue: string): Boolean;
const
  CHex = ['0'..'9', 'a'..'f', 'A'..'F'];
begin
  AValue := '';

  for var I := 1 to Length(AText) do
  begin
    if (AText[I] = '%')
      and not ((I + 2 <= Length(AText)) and CharInSet(AText[I + 1], CHex) and CharInSet(AText[I + 2], CHex)) then
    begin
      Exit(False);
    end;
  end;

  AValue := TURLEncoding.URIDecode(AText, APlusAsSpace);
  Result := True;
end;

class function TUrlLink.TryParse(const AUri: string; out ALink: TUrlLink): Boolean;
begin
  ALink := Default(TUrlLink);
  var LRest := AUri.Trim;
  var LColon := LRest.IndexOf(':');

  if (LColon < 1) or not IsScheme(LRest.Substring(0, LColon)) then
  begin
    Exit(False);
  end;

  var LLink := Default(TUrlLink);
  LLink.Scheme := LRest.Substring(0, LColon).ToLower;
  LRest := LRest.Substring(LColon + 1);

  { 주의: <b>나눈 다음에 푼다.</b> 먼저 풀면 값 안에 든 %26(&)·%2F(/)·%23(#)이 구분자로 바뀐다. }
  var LHash := LRest.IndexOf('#');

  if LHash >= 0 then
  begin
    if not TryUriDecode(LRest.Substring(LHash + 1), False, LLink.Fragment) then
    begin
      Exit(False);
    end;

    LRest := LRest.Substring(0, LHash);
  end;

  var LQuery := LRest.IndexOf('?');

  if LQuery >= 0 then
  begin
    for var LItem in LRest.Substring(LQuery + 1).Split(['&']) do
    begin
      if LItem = '' then
      begin
        Continue;
      end;

      var LEqual := LItem.IndexOf('=');
      var LName := if LEqual >= 0 then LItem.Substring(0, LEqual) else LItem;
      var LValue := if LEqual >= 0 then LItem.Substring(LEqual + 1) else '';
      var LParam: TPair<string, string>;

      if not TryUriDecode(LName, True, LParam.Key) or not TryUriDecode(LValue, True, LParam.Value) then
      begin
        Exit(False);
      end;

      LLink.Params := LLink.Params + [LParam];
    end;

    LRest := LRest.Substring(0, LQuery);
  end;

  for var LPart in LRest.Split(['/']) do
  begin
    if LPart = '' then
    begin
      Continue;
    end;

    var LSegment: string;

    if not TryUriDecode(LPart, False, LSegment) then
    begin
      Exit(False);
    end;

    LLink.Segments := LLink.Segments + [LSegment];
  end;

  ALink := LLink;
  Result := True;
end;

{$ENDREGION}

{$REGION 'TUrlProtocol'}

class function TUrlProtocol.CommandExe(const ACommand: string): string;
begin
  var LCommand := ACommand.Trim;

  if LCommand = '' then
  begin
    Exit('');
  end;

  if LCommand.StartsWith('"') then
  begin
    var LClose := LCommand.IndexOf('"', 1);

    if LClose < 0 then
    begin
      Exit(LCommand.Substring(1));
    end;

    Exit(LCommand.Substring(1, LClose - 1));
  end;

  var LSpace := LCommand.IndexOf(' ');

  if LSpace < 0 then
  begin
    Exit(LCommand);
  end;

  Result := LCommand.Substring(0, LSpace);
end;

class function TUrlProtocol.RegisteredExe(const ASpec: TUrlProtocolSpec): string;
begin
  Result := '';

  if ASpec.Scheme = '' then
  begin
    Exit;
  end;

  var LReg := TRegistry.Create(KEY_READ);
  try
    LReg.RootKey := HKEY_CURRENT_USER;

    if not LReg.OpenKeyReadOnly(CClassesKey + '\' + ASpec.Scheme + '\shell\open\command') then
    begin
      Exit;
    end;

    Result := CommandExe(LReg.ReadString(''));
    LReg.CloseKey;
  finally
    LReg.Free;
  end;
end;

class function TUrlProtocol.State(const ASpec: TUrlProtocolSpec): TUrlProtocolState;
begin
  Result := upsNone;

  if ASpec.Scheme = '' then
  begin
    Exit;
  end;

  var LReg := TRegistry.Create(KEY_READ);
  try
    LReg.RootKey := HKEY_CURRENT_USER;

    if not LReg.KeyExists(CClassesKey + '\' + ASpec.Scheme) then
    begin
      Exit;
    end;
  finally
    LReg.Free;
  end;

  if SameText(RegisteredExe(ASpec), ParamStr(0)) then
  begin
    Exit(upsThisExe);
  end;

  Result := upsOtherExe;
end;

class procedure TUrlProtocol.Register(const ASpec: TUrlProtocolSpec);
begin
  if ASpec.Scheme = '' then
  begin
    raise Exception.Create(Format(SRes(@SFileAssocRegistryWriteFailedFormat), [ASpec.Scheme]));
  end;

  var LExe := ParamStr(0);
  var LKey := CClassesKey + '\' + ASpec.Scheme;

  var LReg := TRegistry.Create(KEY_ALL_ACCESS);
  try
    LReg.RootKey := HKEY_CURRENT_USER;

    if not LReg.OpenKey(LKey, True) then
    begin
      raise Exception.Create(Format(SRes(@SFileAssocRegistryWriteFailedFormat), [ASpec.Scheme]));
    end;

    LReg.WriteString('', ASpec.DisplayName);
    // 주의: 이 빈 값이 있어야 셸·브라우저가 이 키를 「URL 프로토콜」로 본다 — 없으면 링크를 눌러도 아무 일이 없다.
    LReg.WriteString('URL Protocol', '');
    LReg.CloseKey;

    if LReg.OpenKey(LKey + '\DefaultIcon', True) then
    begin
      LReg.WriteString('', Format('"%s",%d', [LExe, ASpec.IconIndex]));
      LReg.CloseKey;
    end;

    if not LReg.OpenKey(LKey + '\shell\open\command', True) then
    begin
      raise Exception.Create(SRes(@SFileAssocRegistryWriteFailedOpenCommand));
    end;

    { 주의: <b>전용 스위치를 "%1" 앞에 둔다</b> — 앱은 그 다음 인자 하나만 URI 로 받고 나머지 스위치를 모두 무시한다.
      "%1" 을 따옴표로 싼다 — 공백이 든 주소가 여러 인자로 쪼개지지 않게. }
    LReg.WriteString('', Format('"%s" %s "%%1"', [LExe, ASpec.Switch]));
    LReg.CloseKey;
  finally
    LReg.Free;
  end;
end;

class procedure TUrlProtocol.Unregister(const ASpec: TUrlProtocolSpec);
begin
  // 주의: 우리 것일 때만 — 그 사이 다른 위치의 사본이나 남이 가져갔으면 뺏지 않는다.
  if State(ASpec) <> upsThisExe then
  begin
    Exit;
  end;

  var LReg := TRegistry.Create(KEY_ALL_ACCESS);
  try
    LReg.RootKey := HKEY_CURRENT_USER;
    LReg.DeleteKey(CClassesKey + '\' + ASpec.Scheme);
  finally
    LReg.Free;
  end;
end;

class function TUrlProtocol.Apply(const ASpec: TUrlProtocolSpec; AWanted: Boolean): Boolean;
begin
  var LNow := State(ASpec) = upsThisExe;

  if LNow = AWanted then
  begin
    Exit(True);
  end;

  try
    if AWanted then
    begin
      Register(ASpec);
    end
    else
    begin
      Unregister(ASpec);
    end;

    Result := True;
  except
    on E: Exception do
    begin
      // 주의: 설정 창이 닫히는 흐름 안이다 — 올리면 다른 설정까지 반영되지 않은 것처럼 보인다(TFileAssoc.Apply 와 같은 까닭).
      TLog.Instance.Error(SRes(@SFileAssocUrlProtocolChangeFailed, [ASpec.Scheme, E.ClassName, E.Message]), LOG_TAG);
      Result := False;
    end;
  end;
end;

class function TUrlProtocol.FindLink(const ASpec: TUrlProtocolSpec; const AArgs: TArray<string>;
  out ALink: TUrlLink): Boolean;
begin
  for var I := 0 to High(AArgs) do
  begin
    if (ASpec.Switch <> '') and ((I = 0) or not SameText(AArgs[I - 1], ASpec.Switch)) then
    begin
      Continue;
    end;

    if TUrlLink.TryParse(AArgs[I], ALink) and SameText(ALink.Scheme, ASpec.Scheme) then
    begin
      Exit(True);
    end;

    { 스위치 다음 인자 하나만 받는다 }
    if ASpec.Switch <> '' then
    begin
      Break;
    end;
  end;

  ALink := Default(TUrlLink);
  Result := False;
end;

class function TUrlProtocol.FindLink(const ASpec: TUrlProtocolSpec; out ALink: TUrlLink): Boolean;
begin
  var LArgs: TArray<string> := nil;

  for var I := 1 to ParamCount do
  begin
    LArgs := LArgs + [ParamStr(I)];
  end;

  Result := FindLink(ASpec, LArgs, ALink);
end;

{$ENDREGION}

var
  FileAssocResStrings: array[0..4] of TResStringItem;

initialization
  FileAssocResStrings[0].Res := @SFileAssocExtProgIdEmpty; FileAssocResStrings[0].Name := 'SFileAssocExtProgIdEmpty';
  FileAssocResStrings[1].Res := @SFileAssocRegistryWriteFailedOpenCommand; FileAssocResStrings[1].Name := 'SFileAssocRegistryWriteFailedOpenCommand';
  FileAssocResStrings[2].Res := @SFileAssocChangeFailed; FileAssocResStrings[2].Name := 'SFileAssocChangeFailed';
  FileAssocResStrings[3].Res := @SFileAssocRegistryWriteFailedFormat; FileAssocResStrings[3].Name := 'SFileAssocRegistryWriteFailedFormat';
  FileAssocResStrings[4].Res := @SFileAssocUrlProtocolChangeFailed; FileAssocResStrings[4].Name := 'SFileAssocUrlProtocolChangeFailed';
  RegisterLangStrings('System.FileAssoc', FileAssocResStrings);

finalization
  UnregisterLangStrings(FileAssocResStrings);

end.
