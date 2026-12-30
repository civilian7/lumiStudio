/// <summary>
///   Extension association (registering and removing file types): "double-click in Explorer opens with this app".
/// </summary>
/// <remarks>
///   Warning: writes only to HKCU (<c>HKEY_CURRENT_USER\Software\Classes</c>). HKLM needs administrator rights,
///   so the app would have to be elevated, and running a document editor as administrator blocks drag and drop
///   from Explorer (drops between processes of different privilege are blocked).
///   HKCU needs no privilege and applies only to that user, without touching others' settings.
///
///   Warning: does not register silently at startup. A file association may be something the user gave to
///   another app, and a program that takes it back on every run is being abusive. Register only when the user
///   turns it on in a settings window.
///
///   Warning: removal deletes only ours. Which app had it before is not recorded, so it cannot be given back:
///   deleting our ProgID reveals the HKLM default (if any) again.
///
///   Warning: registering does not mean it opens. The app the user chose in Explorer's "Open with"
///   (<c>UserChoice</c>) wins over the registration in <c>Software\Classes</c>. That choice belongs to the user and is
///   protected by Windows, so it is not changed here. Even without it, if another app remains in
///   <c>FileExts\&lt;extension&gt;\OpenWithProgids</c>, Windows does not use the registration and asks which app.
///   Check the current state with <see cref="TFileAssoc.State"/>; changing it is done by the user in Explorer.
///
///   <para>Warning: why it is in a library: this code has nothing specific to an app. Only the four of
///   extension, ProgID, display name and icon index differ; the rest (registry location, deleting only when ours,
///   shell notification) is all the same. Copy it per app and one day one of them will omit
///   <c>SHChangeNotify</c>, and the symptom is "registered but Explorer does not know".</para>
///
///   <para>Warning: URL protocols are here too (<see cref="TUrlProtocol"/>): writing the <c>URL Protocol</c>
///   value and the open command to <c>HKCU\Software\Classes\&lt;scheme&gt;</c> is the same place and the same rules as
///   extension association (HKCU only, only when the user turns it on, delete only ours). Do not copy it per app.</para>
/// </remarks>
unit System.FileAssoc;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>One file type to associate: all four things that differ per app are here.</summary>
  TFileAssocSpec = record
    /// <summary>Extension, including the dot (e.g. <c>'.md'</c>).</summary>
    Extension: string;
    /// <summary>ProgID. Contains company, product and version so it does not clash with others (MS recommendation).
    ///   E.g. <c>'LumiMD.Document.1'</c>.</summary>
    ProgId: string;
    /// <summary>Name shown in the "Type" column of Explorer (e.g. <c>'마크다운 문서'</c>).</summary>
    TypeName: string;
    /// <summary>Icon index inside the executable. Usually 0 (the first icon).</summary>
    IconIndex: Integer;

    /// <summary>Creates one specification.</summary>
    /// <param name="AExtension">Extension including the dot. A dot is added if missing.</param>
    /// <param name="AProgId">ProgID.</param>
    /// <param name="ATypeName">Display name.</param>
    /// <param name="AIconIndex">Icon index (default 0).</param>
    class function Make(const AExtension, AProgId, ATypeName: string;
      AIconIndex: Integer = 0): TFileAssocSpec; static;
  end;

  /// <summary>Whether that extension now opens with this executable.</summary>
  TFileAssocState = (
    /// <summary>This executable is not registered, and it does not open with this executable either.</summary>
    fasNone,
    /// <summary>Registered but does not open with this executable. It opens with another app (such as one the user chose
    ///   in "Open with"), or Windows asks because several apps can handle it: this happens when an <c>xxx_auto_file</c>
    ///   left behind by "Open with" exists.</summary>
    fasOverridden,
    /// <summary>Opens with this executable.</summary>
    fasThisExe
  );

  /// <summary>Registers and removes extension associations. Holds no state.</summary>
  TFileAssoc = record
  strict private
    /// <summary>Full path of the running file.</summary>
    class function ExePath: string; static;
    /// <summary>What Windows uses for this extension (<c>AssocQueryString</c>). Empty if none.</summary>
    class function Query(const AExtension: string; AWhat: Integer): string; static;
    /// <summary>Whether <c>Software\Classes</c> has our registration opening this executable.</summary>
    /// <param name="ASpec">Specification to look at.</param>
    /// <param name="AUserOnly">Look only at the current user's. Otherwise also at all users' (written by installers).</param>
    class function HasOurs(const ASpec: TFileAssocSpec; AUserOnly: Boolean): Boolean; static;
  public
    /// <summary>Executable Windows opens this extension with, reflecting the user's choice too. Empty if none.</summary>
    /// <param name="AExtension">Extension including the dot.</param>
    class function CurrentExe(const AExtension: string): string; static;
    /// <summary>ProgID Windows uses for this extension. Empty if none.</summary>
    /// <param name="AExtension">Extension including the dot.</param>
    class function CurrentProgId(const AExtension: string): string; static;
    /// <summary>Decides the state from what was seen.</summary>
    /// <param name="ARegistered">Whether our registration exists.</param>
    /// <param name="ACurrentExe">Executable Windows opens this extension with.</param>
    /// <param name="AThisExe">This executable.</param>
    class function StateOf(ARegistered: Boolean; const ACurrentExe, AThisExe: string): TFileAssocState; static;
    /// <summary>Current state: looks at the app Windows really uses.</summary>
    /// <param name="ASpec">Specification to look at.</param>
    class function State(const ASpec: TFileAssocSpec): TFileAssocState; static;

    /// <summary>Whether this extension really opens with this executable (<see cref="State"/> is <c>fasThisExe</c>).</summary>
    /// <param name="ASpec">Specification to check.</param>
    /// <returns><c>True</c> if it opens with this executable. <c>False</c> if only registered and not opening.</returns>
    /// <remarks>
    ///   Warning: it does not only check that the ProgID is ours: it compares the executable path too.
    ///   If the app is moved to another folder or reinstalled, the ProgID stays while the command line points to a
    ///   nonexistent path, and double-click silently fails. It must then count as "not associated" so there is
    ///   a chance to register again.
    /// </remarks>
    class function IsRegistered(const ASpec: TFileAssocSpec): Boolean; static;

    /// <summary>Associates the extension with this executable (current user).</summary>
    /// <param name="ASpec">Specification to register.</param>
    /// <remarks>Adds the ProgID to <c>OpenWithProgids</c> so it also appears in the "Open with" list. If the user chose
    ///   another app, <see cref="State"/> is <c>fasOverridden</c> even after registering.</remarks>
    /// <exception cref="Exception">Raised if the registry cannot be written.</exception>
    class procedure Register(const ASpec: TFileAssocSpec); static;

    /// <summary>Removes the association: deletes only ours. Our registration is deleted even if another app is
    ///   winning. If the app overwritten at registration still exists, it is restored to that app.</summary>
    /// <param name="ASpec">Specification to remove.</param>
    class procedure Unregister(const ASpec: TFileAssocSpec); static;

    /// <summary>Brings it to the wanted state: does nothing if already in that state.</summary>
    /// <param name="ASpec">Target specification.</param>
    /// <param name="AWanted"><c>True</c> to associate.</param>
    /// <returns><c>True</c> if our registration matches <paramref name="AWanted"/>. <c>False</c> if changing it failed
    ///   (exceptions are not let out). Another app may win even after registering, so check with <see cref="State"/>
    ///   whether it really opens.</returns>
    /// <remarks>
    ///   Warning: this is the entry point used by settings windows. It is called while the window is closing, so
    ///   raising would make it look as if other settings were not applied either. It catches and logs here and
    ///   reports failure only as <c>False</c>.
    ///   <para>Warning: the registry is not touched if nothing changed: if a shell notification went out just
    ///   from opening the settings window and pressing OK, Explorer would refresh for nothing.</para>
    /// </remarks>
    class function Apply(const ASpec: TFileAssocSpec; AWanted: Boolean): Boolean; static;
  end;

  /// <summary>One URL protocol to register: <c>scheme://…</c> links go to this app.</summary>
  TUrlProtocolSpec = record
    /// <summary>Registry default value (e.g. <c>'URL:LumiMD'</c>). It is customary to start with "URL:".</summary>
    DisplayName: string;
    /// <summary>Icon index inside the executable. Usually 0 (the first icon).</summary>
    IconIndex: Integer;
    /// <summary>Scheme, lowercase, without <c>:</c> (e.g. <c>'lumimd'</c>).</summary>
    Scheme: string;
    /// <summary>Dedicated switch before <c>"%1"</c> (e.g. <c>'--uri'</c>). Warning: the app should take only the next argument as the URI.</summary>
    Switch: string;

    /// <summary>Creates one specification.</summary>
    /// <param name="AScheme">Scheme (converted to lowercase).</param>
    /// <param name="ADisplayName">Registry default value.</param>
    /// <param name="ASwitch">Dedicated switch.</param>
    /// <param name="AIconIndex">Icon index (default 0).</param>
    class function Make(const AScheme, ADisplayName, ASwitch: string; AIconIndex: Integer = 0): TUrlProtocolSpec; static;
  end;

  /// <summary>One received link: <c>scheme://path?name=value#fragment</c> parsed.</summary>
  /// <remarks>Warning: these are values from outside: any web page can open a link of this app. Treat values only
  ///   as input, and do not use them to delete or send things without asking.</remarks>
  TUrlLink = record
    /// <summary>Scheme (lowercase).</summary>
    Scheme: string;
    /// <summary>Path segments, percent-decoded. <c>'app://open/환자/12'</c> gives <c>open</c>, <c>'환자'</c>, <c>12</c>.
    ///   The host position is also the first segment. There are no empty segments (browsers sometimes append a
    ///   trailing <c>/</c>).</summary>
    Segments: TArray<string>;
    /// <summary>After <c>#</c>.</summary>
    Fragment: string;
    /// <summary>Names and values after <c>?</c>, in the order received.</summary>
    Params: TArray<TPair<string, string>>;

    /// <summary>The segments joined with <c>/</c>.</summary>
    function Path: string;
    /// <summary>First value of the name (case-insensitive). <paramref name="ADefault"/> if none.</summary>
    /// <param name="AName">Name.</param>
    /// <param name="ADefault">Value when absent.</param>
    function Value(const AName: string; const ADefault: string = ''): string;
    /// <summary>Parses a link. Accepts both <c>scheme://…</c> and <c>scheme:…</c>.</summary>
    /// <param name="AUri">The link as received.</param>
    /// <param name="ALink">The parsed result.</param>
    /// <returns>False if there is no scheme or the percent encoding is broken.</returns>
    class function TryParse(const AUri: string; out ALink: TUrlLink): Boolean; static;
  end;

  /// <summary>To whom the scheme is currently registered.</summary>
  TUrlProtocolState = (
    /// <summary>To no one.</summary>
    upsNone,
    /// <summary>To this executable.</summary>
    upsThisExe,
    /// <summary>To another executable (including the same app in another location).</summary>
    upsOtherExe
  );

  /// <summary>Registers and removes URL protocols (current user). Holds no state.</summary>
  TUrlProtocol = record
  public
    /// <summary>First token (executable) of a command line, with quotes removed. Empty if empty.</summary>
    /// <param name="ACommand">The raw open command in the registry.</param>
    class function  CommandExe(const ACommand: string): string; static;
    /// <summary>Executable of the registered open command. Empty if not registered.</summary>
    /// <param name="ASpec">Specification to look at.</param>
    class function  RegisteredExe(const ASpec: TUrlProtocolSpec): string; static;
    /// <summary>Current state.</summary>
    /// <param name="ASpec">Specification to look at.</param>
    /// <remarks>Warning: it compares the executable too: with several portable copies or a moved folder, the
    ///   scheme exists but the command points to a different (or missing) path. Treating that as "registered" removes
    ///   the chance to register again.</remarks>
    class function  State(const ASpec: TUrlProtocolSpec): TUrlProtocolState; static;
    /// <summary>Registers to this executable, overwriting another registration (the user turned it on).</summary>
    /// <param name="ASpec">Specification to register.</param>
    /// <exception cref="Exception">Raised if the registry cannot be written.</exception>
    class procedure Register(const ASpec: TUrlProtocolSpec); static;
    /// <summary>Removes: deletes only when it is this executable.</summary>
    /// <param name="ASpec">Specification to remove.</param>
    class procedure Unregister(const ASpec: TUrlProtocolSpec); static;
    /// <summary>Brings it to the wanted state: does nothing if already there. Lets no exception out.</summary>
    /// <param name="ASpec">Target specification.</param>
    /// <param name="AWanted"><c>True</c> to register.</param>
    /// <returns>True if the current state matches what is wanted. False if changing failed (logged only).</returns>
    class function  Apply(const ASpec: TUrlProtocolSpec; AWanted: Boolean): Boolean; static;
    /// <summary>Finds the link this app received in the arguments: looks only at the one argument right after the
    ///   dedicated switch (if the switch is empty, the first argument starting with the scheme).</summary>
    /// <param name="ASpec">Registered specification.</param>
    /// <param name="AArgs">Command line arguments. For an already running app, those given by
    ///   <c>Application.OnSecondInstance</c>.</param>
    /// <param name="ALink">Link found.</param>
    /// <returns>True if there is a link of this scheme.</returns>
    class function  FindLink(const ASpec: TUrlProtocolSpec; const AArgs: TArray<string>; out ALink: TUrlLink): Boolean; overload; static;
    /// <summary>Finds it in the command line of this run.</summary>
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
