unit Vcl.Help.Doc;

// Store that reads the body of context help (THelpMode) from an external JSON document.
// The file is JSON and only the body inside it is Markdown.
// It is a two-level overlay: a site file (hoUser) on top of the shipped one (hoBase). For the same key
// the site file wins. It contains only pure logic with no network or UI, plus file IO.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

resourcestring
  /// <summary>Text of the "more details" link. To get the translation, read it with <c>SRes(@HELP_SEE_CAPTION)</c>.</summary>
  HELP_SEE_CAPTION = '자세히 →';
  SHelpDocReadFailedFormat = '도움말 문서를 읽지 못했습니다: %s';
  SHelpDocNoEntriesFormat = '도움말 문서에 entries 가 없습니다: %s';
  SHelpDocEntryNotObjectFormat = '도움말 항목 "%s" 가 객체가 아닙니다 — 건너뜁니다';
  SHelpDocEntryTextNotStringFormat = '도움말 항목 "%s" 의 text 가 문자열이 아닙니다 — 기존 본문을 유지합니다';
  SHelpDocEntrySeeNotStringFormat = '도움말 항목 "%s" 의 see 가 문자열이 아닙니다 — 기존 값을 유지합니다';
  SHelpDocEntryUpdatedNotStringFormat = '도움말 항목 "%s" 의 updated 가 문자열이 아닙니다 — 기존 값을 유지합니다';
  SHelpDocEntryUnknownStateFormat = '도움말 항목 "%s" 의 state 값 "%s" 을(를) 알 수 없습니다 — 무시합니다';
  SHelpDocEntryUnknownSourceFormat = '도움말 항목 "%s" 의 source 값 "%s" 을(를) 알 수 없습니다 — 무시합니다';

const
  /// <summary>Scheme used by the "more details" link. The viewer sees it and opens the manual.</summary>
  HELP_MANUAL_SCHEME = 'scmanual:';

type
  /// <summary>Which layer the help body came from.</summary>
  THelpOrigin = (
    hoNone,
    hoBase,
    hoUser
  );

  /// <summary>Review state. Tells an AI draft from one checked by a person.</summary>
  THelpState = (
    hsDraft,
    hsReviewed
  );

  /// <summary>Who wrote the body.</summary>
  THelpSource = (
    hspHuman,
    hspAI
  );

  /// <summary>One help entry.</summary>
  THelpEntry = record
    /// <summary>Help key. The <see cref="THelpDoc"/> dictionary compares this key
    ///   case-insensitively — it assumes ASCII identifiers (like Delphi component <c>Name</c>s).</summary>
    Key: string;
    /// <summary>Body (Markdown).</summary>
    Text: string;
    /// <summary>Review state. In the document file it is written as the string
    ///   <see cref="THelpStateHelper.ToString"/> produces.</summary>
    State: THelpState;
    /// <summary>Who authored it. In the document file it is written as the string
    ///   <see cref="THelpSourceHelper.ToString"/> produces.</summary>
    Source: THelpSource;
    /// <summary>Last modified time (ISO8601). Warning: the string written in the file is kept as is and not interpreted —
    ///   parsing hand-edited files with various time zones and formats only has something to lose if it fails.</summary>
    Updated: string;
    /// <summary>The layer this item's value was last filled from. Shows which of the base/user files decided the
    ///   value; not written to the document file (the loader fills it).</summary>
    Origin: THelpOrigin;
    /// <summary>Section of the user manual that covers this item in more detail.
    ///   "file name#section title", such as <c>'03-내보내기#pdf'</c>. Empty string if none.</summary>
    /// <remarks>
    ///   Shown as a "more details" link at the end of the snippet help; pressing it has <c>TManual.Show</c> open that
    ///   section. Warning: whether the referenced section actually exists is checked by the build gate —
    ///   at run time a missing section only opens the first page without an error (better than an error window
    ///   popping up where help should be).
    /// </remarks>
    See: string;
  end;

  /// <summary>Helper linking <see cref="THelpState"/> to its string form in the document file.</summary>
  THelpStateHelper = record helper for THelpState
    /// <summary>Converts to the string written in the document file.</summary>
    /// <returns><c>hsDraft</c> → <c>'draft'</c>, <c>hsReviewed</c> → <c>'reviewed'</c>.
    ///   This string is a contract that must round-trip with the value <see cref="THelpDoc"/> recognizes when
    ///   reading the file — the editor writes this value to the file too.</returns>
    function ToString: string;
  end;

  /// <summary>Helper linking <see cref="THelpSource"/> to its string form in the document file.</summary>
  THelpSourceHelper = record helper for THelpSource
    /// <summary>Converts to the string written in the document file.</summary>
    /// <returns><c>hspHuman</c> → <c>'human'</c>, <c>hspAI</c> → <c>'ai'</c>.
    ///   This string is a contract that must round-trip with the value <see cref="THelpDoc"/> recognizes when
    ///   reading the file — the editor writes this value to the file too.</returns>
    function ToString: string;
  end;

  /// <summary>
  ///   Help document store. Lays the site file (<c>hoUser</c>) over the base text (<c>hoBase</c>).
  /// </summary>
  /// <remarks>
  ///   Warning: for the same key the site file wins — if what was fixed on site were overwritten by the shipped
  ///   one, there would be no reason to fix it.
  ///   Warning: merging is per field, not per whole entry. If a site file entry has no <c>text</c> key, the
  ///   existing body is kept, and <c>state</c>, <c>source</c> and <c>updated</c> are laid on by the same rule — so that
  ///   a site edit like "keep the body and only fix the review mark by hand" works naturally. To empty the body on
  ///   purpose, write <c>"text": ""</c> explicitly.
  ///   A new key only in the site file is made a new entry, with the other fields filled with defaults
  ///   (<c>hsDraft</c>/<c>hspHuman</c>/empty string).
  ///   Warning: keys are case-insensitive (<c>TIStringComparer.Ordinal</c>). Automatic keys come from Delphi
  ///   component <c>Name</c>s, and Delphi identifiers are case-insensitive themselves — but this comparison assumes
  ///   ASCII identifiers. For non-ASCII strings the case folding of <c>TIStringComparer.Ordinal</c> may differ
  ///   from <c>SameText</c>, so do not use Korean or the like in keys.
  ///   Warning: entries are not filtered by <c>State</c>. Hiding unreviewed ones would leave nothing showing on
  ///   site. Managing review is the editor's job.
  ///   Warning: this class assumes it is called only from the main thread — so it has no lock. <c>Load</c>
  ///   calls <c>Clear</c> first, so if it were moved to a background thread because file IO is slow, a reader on
  ///   another thread could see an empty dictionary or access it during rehashing and get an AV.
  /// </remarks>
  THelpDoc = class
  strict private
    class var FEntries: TDictionary<string, THelpEntry>;
    class constructor Create;
    class destructor Destroy;
    class procedure MergeFile(const AFileName: string; AOrigin: THelpOrigin);
  public
    /// <summary>Reads and merges both layers. May be called repeatedly; each call reads from scratch.</summary>
    /// <param name="ABaseDir">Shipped help folder. Skipped if empty.</param>
    /// <param name="AUserDir">Site help folder. Skipped if empty.</param>
    /// <param name="ALang">Language code (e.g. <c>'ko'</c>). The file name is <c>help.&lt;lang&gt;.json</c>.</param>
    class procedure Load(const ABaseDir, AUserDir, ALang: string);
    /// <summary>Body (Markdown) for the key. Empty string if none.</summary>
    class function  Text(const AKey: string): string;
    /// <summary>
    ///   Returns the body with a "more details" link appended (when there is <see cref="THelpEntry.See"/>).
    /// </summary>
    /// <param name="AKey">Help key.</param>
    /// <returns>Body + link. Empty string if the key is missing or the body is empty; the body as is if <c>See</c> is empty.</returns>
    /// <remarks>
    ///   The link uses the <c>scmanual:</c> scheme, so it works only if the viewer intercepts it
    ///   (<c>Vcl.Help.WebViewer</c> does). Without an intercepting viewer it stays as unclickable text and nothing
    ///   breaks.
    ///   <para><see cref="HelpUseDocs"/> plugs this in as the resolver, so the app need not call it separately.</para>
    /// </remarks>
    class function  TextWithSee(const AKey: string): string;
    /// <summary>Returns the whole entry.</summary>
    /// <returns>True if the key exists.</returns>
    class function  TryGet(const AKey: string; out AEntry: THelpEntry): Boolean;
    /// <summary>The layer that last touched this entry. <c>hoNone</c> if there is no key.</summary>
    /// <remarks>
    ///   Warning: it may differ from where the body came from. Merging is per field, so if the site file fixed
    ///   only <c>state</c> of the same key, <c>Text</c> is the shipped one but this value is <c>hoUser</c>.
    ///   It is for marking "entries changed on site", not "the source of the body".
    /// </remarks>
    class function  Origin(const AKey: string): THelpOrigin;
    /// <summary>All keys held (unsorted).</summary>
    class function  Keys: TArray<string>;
    /// <summary>Number of entries held.</summary>
    class function  Count: Integer;
    /// <summary>Empties everything.</summary>
    class procedure Clear;
  end;

/// <summary>Returns the standard site folder <c>%APPDATA%\&lt;app name&gt;\help</c>.</summary>
/// <returns>Empty string if the <c>APPDATA</c> environment variable is empty (service accounts etc.) —
///   so that a relative path is not wrongly composed against the CWD.</returns>
function HelpDefaultUserDir(const AAppName: string): string;

/// <summary>
///   Connects <c>THelpMode.OnResolve</c> to <see cref="THelpDoc"/>.
/// </summary>
/// <remarks>
///   Warning: the app only needs two lines, <c>THelpDoc.Load</c> and this function.
///   <para>The key is decided in this order — if the control has a <c>HelpKeyword</c>, that is the key;
///   otherwise it falls back to <c>&lt;form class&gt;.&lt;control name&gt;</c> made by <c>HelpAutoKey</c>
///   (inside a frame, the frame name goes in the middle). A runtime-created control without <c>Name</c> has no key
///   and gets no help — give it a <c>Name</c> or <c>HelpKeyword</c> to attach some.</para>
/// </remarks>
procedure HelpUseDocs;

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
    Format('[%s](<%s%s>)', [SRes(@HELP_SEE_CAPTION), HELP_MANUAL_SCHEME, LSee]);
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

function HelpDefaultUserDir(const AAppName: string): string;
begin
  var LAppData := GetEnvironmentVariable('APPDATA');
  if LAppData = '' then
  begin
    Result := '';
    Exit;
  end;

  Result := TPath.Combine(TPath.Combine(LAppData, AAppName), 'help');
end;

procedure HelpUseDocs;
begin
  THelpMode.OnResolve :=
    function(AControl: TControl; const AKeyword: string; AContext: Integer): string
    begin
      var LKey := AKeyword;
      if LKey = '' then
      begin
        LKey := HelpAutoKey(AControl);
      end;

      Result := THelpDoc.TextWithSee(LKey);
    end;
end;

var
  DocResStrings: array[0..8] of TResStringItem;

initialization
  DocResStrings[0].Res := @HELP_SEE_CAPTION; DocResStrings[0].Name := 'HELP_SEE_CAPTION';
  DocResStrings[1].Res := @SHelpDocReadFailedFormat; DocResStrings[1].Name := 'SHelpDocReadFailedFormat';
  DocResStrings[2].Res := @SHelpDocNoEntriesFormat; DocResStrings[2].Name := 'SHelpDocNoEntriesFormat';
  DocResStrings[3].Res := @SHelpDocEntryNotObjectFormat; DocResStrings[3].Name := 'SHelpDocEntryNotObjectFormat';
  DocResStrings[4].Res := @SHelpDocEntryTextNotStringFormat; DocResStrings[4].Name := 'SHelpDocEntryTextNotStringFormat';
  DocResStrings[5].Res := @SHelpDocEntrySeeNotStringFormat; DocResStrings[5].Name := 'SHelpDocEntrySeeNotStringFormat';
  DocResStrings[6].Res := @SHelpDocEntryUpdatedNotStringFormat; DocResStrings[6].Name := 'SHelpDocEntryUpdatedNotStringFormat';
  DocResStrings[7].Res := @SHelpDocEntryUnknownStateFormat; DocResStrings[7].Name := 'SHelpDocEntryUnknownStateFormat';
  DocResStrings[8].Res := @SHelpDocEntryUnknownSourceFormat; DocResStrings[8].Name := 'SHelpDocEntryUnknownSourceFormat';
  RegisterLangStrings('Vcl.Help.Doc', DocResStrings);

finalization
  UnregisterLangStrings(DocResStrings);

end.
