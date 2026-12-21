unit Vcl.Help.Doc;

// 컨텍스트 도움말(THelpMode)의 본문을 외부 JSON 문서에서 읽어 오는 저장소.
// 파일은 JSON 이고 그 안의 본문만 마크다운이다.
// 배포본(hoBase) 위에 현장 파일(hoUser)을 얹는 2단 오버레이 구조다 — 같은 키는
// 현장 파일이 이긴다. 네트워크·UI 를 쓰지 않는 순수 로직 + 파일 IO 만 담는다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

resourcestring
  /// <summary>「자세히 →」 링크의 글자. 번역을 받으려면 <c>SRes(@SC_HELP_SEE_CAPTION)</c> 로 읽는다.</summary>
  SC_HELP_SEE_CAPTION = '자세히 →';
  SHelpDocReadFailedFormat = '도움말 문서를 읽지 못했습니다: %s';
  SHelpDocNoEntriesFormat = '도움말 문서에 entries 가 없습니다: %s';
  SHelpDocEntryNotObjectFormat = '도움말 항목 "%s" 가 객체가 아닙니다 — 건너뜁니다';
  SHelpDocEntryTextNotStringFormat = '도움말 항목 "%s" 의 text 가 문자열이 아닙니다 — 기존 본문을 유지합니다';
  SHelpDocEntrySeeNotStringFormat = '도움말 항목 "%s" 의 see 가 문자열이 아닙니다 — 기존 값을 유지합니다';
  SHelpDocEntryUpdatedNotStringFormat = '도움말 항목 "%s" 의 updated 가 문자열이 아닙니다 — 기존 값을 유지합니다';
  SHelpDocEntryUnknownStateFormat = '도움말 항목 "%s" 의 state 값 "%s" 을(를) 알 수 없습니다 — 무시합니다';
  SHelpDocEntryUnknownSourceFormat = '도움말 항목 "%s" 의 source 값 "%s" 을(를) 알 수 없습니다 — 무시합니다';

const
  /// <summary>「자세히 →」 링크가 쓰는 스킴. 표시기가 이것을 보고 설명서를 연다.</summary>
  SC_HELP_MANUAL_SCHEME = 'scmanual:';

type
  /// <summary>도움말 본문이 어느 계층에서 왔는지.</summary>
  THelpOrigin = (
    hoNone,
    hoBase,
    hoUser
  );

  /// <summary>검수 상태. AI 초안과 사람이 확인한 것을 가른다.</summary>
  THelpState = (
    hsDraft,
    hsReviewed
  );

  /// <summary>본문을 누가 썼는지.</summary>
  THelpSource = (
    hspHuman,
    hspAI
  );

  /// <summary>도움말 항목 하나.</summary>
  THelpEntry = record
    /// <summary>도움말 키. <see cref="THelpDoc"/> 사전은 이 키를 대소문자
    ///   구분 없이 비교한다 — ASCII 식별자(델파이 컴포넌트 <c>Name</c> 계열)를 전제한다.</summary>
    Key: string;
    /// <summary>본문(마크다운).</summary>
    Text: string;
    /// <summary>검수 상태. 문서 파일에는 <see cref="THelpStateHelper.ToString"/> 이
    ///   내는 문자열로 적힌다.</summary>
    State: THelpState;
    /// <summary>작성 주체. 문서 파일에는 <see cref="THelpSourceHelper.ToString"/> 이
    ///   내는 문자열로 적힌다.</summary>
    Source: THelpSource;
    /// <summary>마지막 수정 시각(ISO8601). 주의: 파일에 적힌 문자열 그대로 두며 해석하지 않는다 —
    ///   시간대·형식이 제각각인 손편집 파일을 파싱하다 실패하면 잃을 것만 있다.</summary>
    Updated: string;
    /// <summary>이 항목의 값이 마지막으로 채워진 계층. base/user 중 어느 파일이
    ///   이 값을 결정했는지를 나타내며, 문서 파일에는 쓰지 않는다(로더가 채운다).</summary>
    Origin: THelpOrigin;
    /// <summary>이 항목을 더 자세히 다루는 <b>사용자 설명서</b>의 절.
    ///   <c>'03-내보내기#pdf'</c> 처럼 «파일이름#절제목». 없으면 빈 문자열.</summary>
    /// <remarks>
    ///   조각 도움말 끝에 「자세히 →」 링크로 나가고, 누르면 <c>TManual.Show</c> 가
    ///   그 절을 연다. 주의: <b>가리키는 절이 실제로 있는지는 빌드 게이트가 검사한다</b> —
    ///   런타임은 없는 절을 만나도 첫 장을 열 뿐 오류를 내지 않는다(도움말 자리에서
    ///   오류 창이 뜨는 것보다 낫다).
    /// </remarks>
    See: string;
  end;

  /// <summary><see cref="THelpState"/> 를 문서 파일의 문자열 표현으로 잇는 helper.</summary>
  THelpStateHelper = record helper for THelpState
    /// <summary>문서 파일에 적을 문자열로 변환합니다.</summary>
    /// <returns><c>hsDraft</c> → <c>'draft'</c>, <c>hsReviewed</c> → <c>'reviewed'</c>.
    ///   이 문자열은 <see cref="THelpDoc"/> 이 파일을 읽을 때 인식하는 값과 왕복해야
    ///   하는 계약이다 — 편집기가 파일에 적는 값도 이것이다.</returns>
    function ToString: string;
  end;

  /// <summary><see cref="THelpSource"/> 를 문서 파일의 문자열 표현으로 잇는 helper.</summary>
  THelpSourceHelper = record helper for THelpSource
    /// <summary>문서 파일에 적을 문자열로 변환합니다.</summary>
    /// <returns><c>hspHuman</c> → <c>'human'</c>, <c>hspAI</c> → <c>'ai'</c>.
    ///   이 문자열은 <see cref="THelpDoc"/> 이 파일을 읽을 때 인식하는 값과 왕복해야
    ///   하는 계약이다 — 편집기가 파일에 적는 값도 이것이다.</returns>
    function ToString: string;
  end;

  /// <summary>
  ///   도움말 문서 저장소. 기본문(<c>hoBase</c>) 위에 현장 파일(<c>hoUser</c>)을 얹는다.
  /// </summary>
  /// <remarks>
  ///   주의: 같은 키는 <b>현장 파일이 이긴다</b> — 현장에서 고친 것이 배포본에 덮이면 고칠 이유가 없다.
  ///   주의: 병합은 <b>항목 통째가 아니라 필드 단위</b>다. 현장 파일의 항목에 <c>text</c> 키가 없으면
  ///   기존 본문을 그대로 두고, <c>state</c>·<c>source</c>·<c>updated</c> 도 각각 같은 규칙으로
  ///   얹는다 — 「본문은 그대로 두고 검수 표시만 손으로 고치고 싶다」는 현장 편집이 자연스럽게
  ///   되도록 하기 위해서다. 본문을 일부러 비우려면 <c>"text": ""</c> 를 명시해야 한다.
  ///   현장 파일에만 있는 새 키는 지금처럼 새 항목으로 만들고, 나머지 필드는 기본값
  ///   (<c>hsDraft</c>/<c>hspHuman</c>/빈 문자열)으로 채운다.
  ///   주의: 키는 <b>대소문자를 구분하지 않는다</b>(<c>TIStringComparer.Ordinal</c>). 자동 키는 델파이
  ///   컴포넌트 <c>Name</c> 에서 나오는데 델파이 식별자 자체가 대소문자 무관이기 때문이다 — 단,
  ///   이 비교는 <b>ASCII 식별자</b>를 전제한 것이다. 비ASCII 문자열은 <c>TIStringComparer.Ordinal</c>
  ///   의 대소문자 접기 규칙이 <c>SameText</c> 와 갈릴 수 있으므로(이 저장소의 실측 기록 참조)
  ///   키에 한글 등을 쓰지 않는다.
  ///   주의: <c>State</c> 로 <b>거르지 않는다</b>. 검수 전이라고 감추면 현장에서 아무것도 안 나온다.
  ///   검수 관리는 편집기의 몫이다.
  ///   주의: 이 클래스는 <b>메인 스레드에서만</b> 호출한다고 가정한다 — 그래서 락이 없다. <c>Load</c> 가
  ///   맨 앞에서 <c>Clear</c> 를 하므로, 파일 IO 가 느리다고 백그라운드 스레드로 옮기면 다른
  ///   스레드의 리더가 빈 사전을 보거나 해시 재구성 도중에 접근해 AV 가 날 수 있다.
  /// </remarks>
  THelpDoc = class
  strict private
    class var FEntries: TDictionary<string, THelpEntry>;
    class constructor Create;
    class destructor Destroy;
    class procedure MergeFile(const AFileName: string; AOrigin: THelpOrigin);
  public
    /// <summary>두 계층을 읽어 합칩니다. 여러 번 불러도 되며, 부를 때마다 처음부터 다시 읽습니다.</summary>
    /// <param name="ABaseDir">배포본 도움말 폴더. 비면 건너뜁니다.</param>
    /// <param name="AUserDir">현장 도움말 폴더. 비면 건너뜁니다.</param>
    /// <param name="ALang">언어 코드(예: <c>'ko'</c>). 파일명은 <c>help.&lt;lang&gt;.json</c>.</param>
    class procedure Load(const ABaseDir, AUserDir, ALang: string);
    /// <summary>키에 해당하는 본문(마크다운). 없으면 빈 문자열.</summary>
    class function  Text(const AKey: string): string;
    /// <summary>
    ///   본문에 <b>「자세히 →」 링크</b>를 붙여 돌려줍니다(<see cref="THelpEntry.See"/> 가 있을 때).
    /// </summary>
    /// <param name="AKey">도움말 키.</param>
    /// <returns>본문 + 링크. 키가 없거나 본문이 비면 빈 문자열, <c>See</c> 가 비면 본문 그대로.</returns>
    /// <remarks>
    ///   링크는 <c>scmanual:</c> 스킴이라 <b>표시기가 가로채야</b> 동작한다
    ///   (<c>Vcl.Help.WebViewer</c> 가 그렇게 한다). 가로채는 표시기가 없으면 안 눌리는
    ///   글자로 남을 뿐 깨지지 않는다.
    ///   <para><see cref="SCHelpUseDocs"/> 가 조회기로 이것을 꽂으므로 앱이 따로 부를 일은 없다.</para>
    /// </remarks>
    class function  TextWithSee(const AKey: string): string;
    /// <summary>항목 전체를 돌려줍니다.</summary>
    /// <returns>키가 있으면 True.</returns>
    class function  TryGet(const AKey: string; out AEntry: THelpEntry): Boolean;
    /// <summary>이 항목을 <b>마지막으로 손댄</b> 계층. 키가 없으면 <c>hoNone</c>.</summary>
    /// <remarks>
    ///   주의: <b>본문이 온 곳과 다를 수 있다.</b> 병합은 필드별이므로, 현장 파일이 같은 키의
    ///   <c>state</c> 만 고쳤으면 <c>Text</c> 는 배포본 것인데 이 값은 <c>hoUser</c> 가 된다.
    ///   「현장에서 고친 항목」을 표시하는 용도이지 「본문의 출처」가 아니다.
    /// </remarks>
    class function  Origin(const AKey: string): THelpOrigin;
    /// <summary>담고 있는 키 전부(정렬 없음).</summary>
    class function  Keys: TArray<string>;
    /// <summary>담고 있는 항목 수.</summary>
    class function  Count: Integer;
    /// <summary>전부 비웁니다.</summary>
    class procedure Clear;
  end;

/// <summary>표준 현장 폴더 <c>%APPDATA%\&lt;앱이름&gt;\help</c> 를 돌려줍니다.</summary>
/// <returns><c>APPDATA</c> 환경변수가 비어 있으면(서비스 계정 등) 빈 문자열 —
///   상대경로를 CWD 기준으로 잘못 조합하지 않기 위해서다.</returns>
function SCHelpDefaultUserDir(const AAppName: string): string;

/// <summary>
///   <c>THelpMode.OnResolve</c> 를 <see cref="THelpDoc"/> 에 잇습니다.
/// </summary>
/// <remarks>
///   주의: 앱은 <c>THelpDoc.Load</c> 와 이 함수 두 줄이면 끝난다.
///   <para>키는 이 순서로 정해진다 — 컨트롤에 <c>HelpKeyword</c> 가 있으면 <b>그것이 키</b>이고,
///   없으면 <c>SCHelpAutoKey</c> 가 만드는 <c>&lt;폼클래스&gt;.&lt;컨트롤이름&gt;</c> 로 떨어진다
///   (프레임 안이면 프레임 이름이 가운데 낀다). <c>Name</c> 이 없는 런타임 생성 컨트롤은
///   키가 없어 도움말이 붙지 않는다 — 붙이려면 <c>Name</c> 이나 <c>HelpKeyword</c> 를 준다.</para>
/// </remarks>
procedure SCHelpUseDocs;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.IOUtils,
  Vcl.WinControls,
  System.Json,
  System.JsonHelpers,
  System.Log,
  Vcl.Help,
  Vcl.Help.Map,
  System.Lang;
{$ENDREGION}

{$REGION 'THelpStateHelper'}
function THelpStateHelper.ToString: string;
begin
  case Self of
    hsDraft:
    begin
      Result := 'draft';
    end;
    hsReviewed:
    begin
      Result := 'reviewed';
    end;
  else
    { 주의: 멤버를 늘리면 여기로 떨어져 새 상태가 'draft' 로 저장된다 — 왕복 계약이 조용히 깨진다.
      멤버를 더할 때 위 분기와 문서의 매핑 표를 함께 고칠 것. }
    begin
      Result := 'draft';
    end;
  end;
end;
{$ENDREGION}

{$REGION 'THelpSourceHelper'}
function THelpSourceHelper.ToString: string;
begin
  case Self of
    hspHuman:
    begin
      Result := 'human';
    end;
    hspAI:
    begin
      Result := 'ai';
    end;
  else
    { 주의: 위 ToString 과 같은 이유 — 멤버를 늘리면 새 주체가 'human' 으로 저장된다. }
    begin
      Result := 'human';
    end;
  end;
end;
{$ENDREGION}

{$REGION 'THelpDoc'}
class constructor THelpDoc.Create;
begin
  // 주의: 대소문자 무시 — 자동 키가 델파이 컴포넌트 Name 에서 나오는데 델파이 식별자는
  // 대소문자를 구분하지 않는다. 클래스 remarks 의 ASCII 전제 참조.
  FEntries := TDictionary<string, THelpEntry>.Create(TIStringComparer.Ordinal);
end;

class destructor THelpDoc.Destroy;
begin
  FreeAndNil(FEntries);
end;

class procedure THelpDoc.MergeFile(const AFileName: string; AOrigin: THelpOrigin);
begin
  if not TFile.Exists(AFileName) then
  begin
    Exit;
  end;

  // 주의: 파싱 실패는 정상 경로다 — 현장에서 손으로 고치다 깨뜨릴 수 있다. 조용히 삼키면
  // "왜 안 바뀌지"를 아무도 못 찾으므로 반드시 로그를 남기고 기본문으로 떨어진다.
  var LRoot := TJsonHelper.LoadObjectFromFile(AFileName);
  if not Assigned(LRoot) then
  begin
    TLog.Instance.Warn(SRes(@SHelpDocReadFailedFormat, [AFileName]), 'HELP');
    Exit;
  end;

  try
    var LEntries := LRoot.PathObj('entries');
    if not Assigned(LEntries) then
    begin
      TLog.Instance.Warn(SRes(@SHelpDocNoEntriesFormat, [AFileName]), 'HELP');
      Exit;
    end;

    for var LPair in LEntries do
    begin
      if LPair.Value.Typ <> jdtObject then
      begin
        TLog.Instance.Warn(SRes(@SHelpDocEntryNotObjectFormat, [LPair.Name]), 'HELP');
        Continue;
      end;

      var LObj := LPair.Value.ObjectValue;

      // 주의: 필드 단위 병합 — 현장 파일에 없는 키는 기존 값을 그대로 둔다(항목을 통째로
      // 덮어쓰지 않는다). 존재 판단은 반드시 Contains 로 한다 — O['k'] 는 없는 키를
      // 만들어 붙이므로 여기서 쓰면 "없음"이 전부 "빈 문자열 있음"으로 둔갑한다.
      var LEntry: THelpEntry;
      if not FEntries.TryGetValue(LPair.Name, LEntry) then
      begin
        LEntry := Default(THelpEntry);
        LEntry.Key := LPair.Name;
      end;

      { 주의: 키가 있는지만 보고 값을 받으면 타입이 어긋난 값(`"text": 123`·`null`)에서
        SafeStr 이 빈 문자열을 돌려주어 <b>배포본 본문이 조용히 지워진다</b>. 손으로 고치는
        파일이라는 것이 이 유닛의 전제이므로, 어긋난 값은 무시하고 경고를 남긴다 —
        state·source 는 이미 그렇게 하는데 여기만 침묵하면 처리가 비대칭이다. }
      if LObj.Contains('text') then
      begin
        if LObj.Types['text'] = jdtString then
        begin
          LEntry.Text := LObj.Str('text');
        end
        else
        begin
          TLog.Instance.Warn(
            SRes(@SHelpDocEntryTextNotStringFormat, [LPair.Name]), 'HELP');
        end;
      end;

      if LObj.Contains('see') then
      begin
        if LObj.Types['see'] = jdtString then
        begin
          LEntry.See := LObj.Str('see');
        end
        else
        begin
          TLog.Instance.Warn(
            SRes(@SHelpDocEntrySeeNotStringFormat, [LPair.Name]), 'HELP');
        end;
      end;

      if LObj.Contains('updated') then
      begin
        if LObj.Types['updated'] = jdtString then
        begin
          LEntry.Updated := LObj.Str('updated');
        end
        else
        begin
          TLog.Instance.Warn(
            SRes(@SHelpDocEntryUpdatedNotStringFormat, [LPair.Name]), 'HELP');
        end;
      end;

      if LObj.Contains('state') then
      begin
        var LStateStr := LObj.Str('state');
        if SameText(LStateStr, 'reviewed') then
        begin
          LEntry.State := hsReviewed;
        end
        else
        if SameText(LStateStr, 'draft') then
        begin
          LEntry.State := hsDraft;
        end
        else
        begin
          TLog.Instance.Warn(SRes(@SHelpDocEntryUnknownStateFormat, [LPair.Name, LStateStr]), 'HELP');
        end;
      end;

      if LObj.Contains('source') then
      begin
        var LSourceStr := LObj.Str('source');
        if SameText(LSourceStr, 'ai') then
        begin
          LEntry.Source := hspAI;
        end
        else
        if SameText(LSourceStr, 'human') then
        begin
          LEntry.Source := hspHuman;
        end
        else
        begin
          TLog.Instance.Warn(SRes(@SHelpDocEntryUnknownSourceFormat, [LPair.Name, LSourceStr]), 'HELP');
        end;
      end;

      // 이 계층의 파일이 항목에 손을 댔으니(필드 하나만 고쳤어도) Origin 은 이 계층이 된다.
      LEntry.Origin := AOrigin;

      FEntries.AddOrSetValue(LEntry.Key, LEntry);
    end;
  finally
    LRoot.Free;
  end;
end;

class procedure THelpDoc.Load(const ABaseDir, AUserDir, ALang: string);
begin
  Clear;

  if ABaseDir <> '' then
  begin
    MergeFile(TPath.Combine(ABaseDir, Format('help.%s.json', [ALang])), hoBase);
  end;

  if AUserDir <> '' then
  begin
    MergeFile(TPath.Combine(AUserDir, Format('help.%s.json', [ALang])), hoUser);
  end;
end;

class function THelpDoc.TextWithSee(const AKey: string): string;
begin
  var LEntry: THelpEntry;

  if not FEntries.TryGetValue(AKey, LEntry) then
  begin
    Exit('');
  end;

  Result := LEntry.Text;

  if (Result = '') or (LEntry.See = '') then
  begin
    Exit;
  end;

  { 주의: 링크 스킴은 표시기가 가로챈다 — 브라우저로 새어 나가면 안 되므로 http 가 아니다.
    가로채는 표시기가 없으면(D2D 기본 표시기) 그냥 안 눌리는 글자로 남는다.
    주의: 주소를 꺾쇠로 감싼다 — 절 이름에 빈칸이나 괄호가 있으면(「PDF 저장」) 맨 주소는 마크다운 링크가 깨진다.
    꺾쇠 안에서 끝을 뜻하는 <·> 만 퍼센트로 바꾼다(받는 쪽이 풀어 쓴다). }
  var LSee := LEntry.See.Replace('<', '%3C').Replace('>', '%3E');
  Result := Result + sLineBreak + sLineBreak +
    Format('[%s](<%s%s>)', [SRes(@SC_HELP_SEE_CAPTION), SC_HELP_MANUAL_SCHEME, LSee]);
end;

class function THelpDoc.Text(const AKey: string): string;
begin
  var LEntry: THelpEntry;
  if FEntries.TryGetValue(AKey, LEntry) then
  begin
    Result := LEntry.Text;
  end
  else
  begin
    Result := '';
  end;
end;

class function THelpDoc.TryGet(const AKey: string; out AEntry: THelpEntry): Boolean;
begin
  Result := FEntries.TryGetValue(AKey, AEntry);
end;

class function THelpDoc.Origin(const AKey: string): THelpOrigin;
begin
  var LEntry: THelpEntry;
  if FEntries.TryGetValue(AKey, LEntry) then
  begin
    Result := LEntry.Origin;
  end
  else
  begin
    Result := hoNone;
  end;
end;

class function THelpDoc.Keys: TArray<string>;
begin
  Result := FEntries.Keys.ToArray;
end;

class function THelpDoc.Count: Integer;
begin
  Result := FEntries.Count;
end;

class procedure THelpDoc.Clear;
begin
  FEntries.Clear;
end;
{$ENDREGION}

function SCHelpDefaultUserDir(const AAppName: string): string;
begin
  var LAppData := GetEnvironmentVariable('APPDATA');
  if LAppData = '' then
  begin
    Result := '';
    Exit;
  end;

  Result := TPath.Combine(TPath.Combine(LAppData, AAppName), 'help');
end;

procedure SCHelpUseDocs;
begin
  THelpMode.OnResolve :=
    function(AControl: TControl; const AKeyword: string; AContext: Integer): string
    begin
      var LKey := AKeyword;
      if LKey = '' then
      begin
        LKey := SCHelpAutoKey(AControl);
      end;

      Result := THelpDoc.TextWithSee(LKey);
    end;
end;

var
  DocResStrings: array[0..8] of TResStringItem;

initialization
  DocResStrings[0].Res := @SC_HELP_SEE_CAPTION; DocResStrings[0].Name := 'SC_HELP_SEE_CAPTION';
  DocResStrings[1].Res := @SHelpDocReadFailedFormat; DocResStrings[1].Name := 'SHelpDocReadFailedFormat';
  DocResStrings[2].Res := @SHelpDocNoEntriesFormat; DocResStrings[2].Name := 'SHelpDocNoEntriesFormat';
  DocResStrings[3].Res := @SHelpDocEntryNotObjectFormat; DocResStrings[3].Name := 'SHelpDocEntryNotObjectFormat';
  DocResStrings[4].Res := @SHelpDocEntryTextNotStringFormat; DocResStrings[4].Name := 'SHelpDocEntryTextNotStringFormat';
  DocResStrings[5].Res := @SHelpDocEntrySeeNotStringFormat; DocResStrings[5].Name := 'SHelpDocEntrySeeNotStringFormat';
  DocResStrings[6].Res := @SHelpDocEntryUpdatedNotStringFormat; DocResStrings[6].Name := 'SHelpDocEntryUpdatedNotStringFormat';
  DocResStrings[7].Res := @SHelpDocEntryUnknownStateFormat; DocResStrings[7].Name := 'SHelpDocEntryUnknownStateFormat';
  DocResStrings[8].Res := @SHelpDocEntryUnknownSourceFormat; DocResStrings[8].Name := 'SHelpDocEntryUnknownSourceFormat';
  SCRegisterResStrings('Vcl.Help.Doc', DocResStrings);

finalization
  SCUnregisterResStrings(DocResStrings);

end.
