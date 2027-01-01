/// <summary>
///   Multilingual support module. Based on external .lang files. Built around the class singleton TLang.Instance;
///   the existing free functions such as SLang/SLangDef are thin wrappers that delegate to Instance for backward
///   compatibility.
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
  ///   Item pairing one <c>resourcestring</c> with its address (<see cref="PResStringRec"/>) and registration key name.
  ///   The generator scans a unit's <c>resourcestring</c> block, makes this array and passes it to
  ///   <see cref="RegisterLangStrings"/>.
  /// </summary>
  TResStringItem = record
    /// <summary>Resource string address from <c>@stringConstant</c>: unique and fixed for the process, used as a key.</summary>
    Res: PResStringRec;
    /// <summary>Identifier name within the unit (e.g. <c>SFileNotFound</c>). The final key is <c>UnitName.Name</c>.</summary>
    Name: string;
  end;

  /// <summary>Text included in the program: language code and the content of a .lang file.</summary>
  TBuiltinLang = record
    Code: string;
    Text: string;
  end;

  /// <summary>Multilingual (i18n) singleton. Thread safe. Accessed through Instance.</summary>
  TLang = class
  strict private
    class var FInstance: TLang;
    class constructor Create;
    class destructor Destroy;
  private
    FAutoLoaded: Boolean;                         // Whether automatic loading of the default language file was already tried. Protected by FLock
    FLangCode: string;
    FLangName: string;
    FLock: TObject;                              // Serialization among writers (reentrant System.TMonitor)
    FMap: TDictionary<string, string>;
    { Warning: lookups (SLang, SRes) do not take FLock but only the read lock of FReadLock, so that the thread
      drawing the screen and the workers do not line up in one queue. So whoever changes FMap or FResCache holds FLock
      and also takes the write lock of FReadLock (the order is always FLock first). }
    FReadLock: TLightweightMREW;
    { resourcestring address → final characters resolved in the current language (translation or compiled original).
      Holds only registered addresses. Cleared entirely when the dictionary, registration table or tracking settings
      change. Protected by FReadLock }
    FResCache: TDictionary<PResStringRec, string>;
    FMissingKeys: TDictionary<string, Boolean>;  // Missing key collection (created lazily). Protected by FLock
    FObserverSeq: Integer;                        // Observer handle sequence. Protected by FLock
    FObservers: TDictionary<Integer, TProc>;      // Handle → callback. Protected by FLock (managed by handle instead of comparing callbacks)
    FResMap: TDictionary<PResStringRec, string>;  // resourcestring address → registration key (UnitName.identifier). Protected by FLock
    FTrackMissing: Boolean;
    FBuiltins: TArray<TBuiltinLang>;              // Built-in text registered by libraries. Protected by FLock
    FFolders: TArray<string>;                     // Folders read after the app's data\lang (AddFolder). Protected by FLock
    FFallbacks: TArray<string>;                   // Languages to fill missing text from, first to look first (Fallbacks). Protected by FLock

    /// <summary>
    ///   Fills keys that are environment values, not translations (font names), only when not in the dictionary.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>SLang</c> returns <c>'[key]'</c> for a missing key. For screen text that stands out nicely, but if
    ///   that value goes into a font name, <c>Font.Name := '[system.font]'</c> silently draws with a substitute
    ///   font. The screen looks fine, but measured and drawn widths differ and text gets clipped, so the problem shows
    ///   in an unrelated place.
    ///   If the .lang file gives a value it wins: this fills only when absent.
    /// </remarks>
    procedure ApplyBuiltinDefaults;
    /// <summary>Reads the default language file once if not yet read.</summary>
    /// <remarks>
    ///   Warning: the constructor set <c>FLangCode</c> to 'ko' while reading nothing. If the app does not call
    ///   <see cref="ChangeLanguage"/>, it says "the current language is ko" while the dictionary is empty, and then
    ///   <c>SLang</c> returns <c>'[key]'</c> instead of the value: the key shows on screen.
    ///   Warning: why this was easy to miss: most screen text is Korean literals and looks fine, and only the few
    ///     places using <c>SLang</c> quietly expose keys.
    ///   It reads at the first lookup so as not to depend on initialization order (reading in the class
    ///   constructor would collapse app startup when the path provider is not ready yet).
    ///   If there is no file, <see cref="Change"/> quietly does nothing.
    /// </remarks>
    procedure EnsureLoaded;
    /// <summary>Clears the address cache. Call while holding FLock.</summary>
    procedure InvalidateResCacheLocked;
    /// <summary>Puts the built-in text of that language, registered by libraries, into AInto. False if none.</summary>
    function LoadBuiltin(const ALangCode: string; AInto: TDictionary<string, string>; var ALangName: string): Boolean;
    /// <summary>Folders where language files are placed: the app's <c>data\lang</c>, then those added by <see cref="AddFolder"/>.</summary>
    function Folders: TArray<string>;
    /// <summary>Files of that language in reading order (later values win).</summary>
    function FilesOf(const ALangCode: string): TArray<string>;
    /// <summary>Records a missing key in the tracking list (only when tracking is on).</summary>
    procedure RecordMissing(const AKey: string);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Global singleton instance.</summary>
    class property Instance: TLang read FInstance;

    /// <summary>Adds a folder to look for language files. Read after the app's <c>data\lang</c>, so its values win.</summary>
    /// <param name="AFolder">Folder shaped like <c>data\lang</c> (<c>&lt;code&gt;.lang</c>, <c>&lt;code&gt;\*.lang</c>). It need not exist yet.</param>
    /// <remarks>
    ///   A place for translations of users without write access to the program folder. The current language is not
    ///   reread: call before <see cref="Change"/>.
    /// </remarks>
    procedure AddFolder(const AFolder: string);
    /// <summary>Removes a folder added with <see cref="AddFolder"/>. The current language is not reread.</summary>
    procedure RemoveFolder(const AFolder: string);
    /// <summary>Reads one language's text into AInto without changing the current one (no <see cref="Fallbacks"/>).</summary>
    /// <param name="AName">Display name of that language (<c>@lang</c>). Empty string if nowhere.</param>
    /// <param name="AExcept">File (full path) not to read. Used to see what that file overrides.</param>
    /// <returns>True if there is at least one built-in text or file.</returns>
    function  ReadTexts(const ALangCode: string; AInto: TDictionary<string, string>; out AName: string;
      const AExcept: string = ''): Boolean;
    /// <summary>Reads one .lang file and puts it into AInto. Takes no lock, so lookups do not stall while reading.</summary>
    class procedure ParseFile(const AFileName: string; AInto: TDictionary<string, string>;
      var ALangName: string); static;
    /// <summary>Puts the lines of a .lang into AInto.</summary>
    class procedure ParseLines(ALines: TStrings; AInto: TDictionary<string, string>; var ALangName: string); static;
    /// <summary>(Key, compiled original) pairs of registered <c>resourcestring</c>. Order is unspecified.</summary>
    function  ResStringTexts: TArray<TPair<string, string>>;
    /// <summary>
    ///   Language codes to fill text missing in the changed language, first to look first (none by default). Not used
    ///   when changing to that language itself or to a language in this list. A <c>resourcestring</c> missing in these
    ///   too gives the compiled original.
    /// </summary>
    property Fallbacks: TArray<string> read FFallbacks write FFallbacks;

    /// <summary>Array of (code, display name) pairs of available languages.</summary>
    function  Available: TArray<TPair<string, string>>;
    /// <summary>Switches the language and notifies observers (restores the previous state if loading fails).</summary>
    procedure Change(const ALangCode: string);
    /// <summary>Display name of the current language.</summary>
    function  CurrentName: string;
    /// <summary>Current language code.</summary>
    function  CurrentCode: string;
    /// <summary>Exports the current map to a sorted .lang file.</summary>
    procedure ExportDefault(const AFileName: string);
    /// <summary>Initializes with the default language (ko).</summary>
    procedure Init;
    /// <summary>Makes a JS snippet exposing the given keys as window._lang.</summary>
    function  DictJs(const AKeys: array of string): string;
    /// <summary>Internal key-value map (for read-only use).</summary>
    function  Map: TDictionary<string, string>;
    /// <summary>Registers a library's text: <see cref="RegisterLangText"/>.</summary>
    procedure RegisterText(const ALangCode: string; const AEmbedded: string);
    /// <summary>Reads a .lang file and merges it into the map.</summary>
    procedure LoadFile(const AFileName: string);
    /// <summary>Registers a language change observer callback.</summary>
    /// <param name="ACallback">Callback called on language change.</param>
    /// <returns>Subscription handle used to remove it. Pass it to UnregisterObserver.</returns>
    function  RegisterObserver(ACallback: TProc): Integer;
    /// <summary>Removes the observer of a handle returned by RegisterObserver (by handle, not comparing callbacks).</summary>
    /// <param name="AId">Subscription handle returned by RegisterObserver. Ignored if invalid.</param>
    procedure UnregisterObserver(AId: Integer);

    /// <summary>
    ///   Fills the <c>resourcestring</c> registration table of one unit. Keys are assembled and stored as
    ///   <c>AUnitName.AItems[i].Name</c>, and later <see cref="ResolveResString"/> calls with that address look up the
    ///   <c>.lang</c> map with this key.
    /// </summary>
    /// <param name="AUnitName">Registering unit name (key prefix). The generator usually takes it from the file name.</param>
    /// <param name="AItems">List of resourcestring address and identifier pairs of that unit.</param>
    /// <remarks>Registering the same address again overwrites the previous key (safe to rerun).</remarks>
    procedure RegisterResStrings(const AUnitName: string; const AItems: array of TResStringItem);
    /// <summary>
    ///   Removes addresses registered with <see cref="RegisterResStrings"/> from the table. Must be called when the BPL
    ///   containing the registering unit is unloaded (<c>UnloadPackage</c>).
    /// </summary>
    /// <param name="AItems">The same list as passed at registration.</param>
    /// <remarks>
    ///   The table key is the <c>PResStringRec</c> address itself, so if items of an unloaded module remain, a
    ///   <c>resourcestring</c> of another module later mapped at the same address is resolved with the wrong key.
    ///   Unregistered items mixed in are ignored, so repeated calls are safe.
    /// </remarks>
    procedure UnregisterResStrings(const AItems: array of TResStringItem);

    /// <summary>Localized string of a key. '[key]' if missing.</summary>
    function  Localize(const AKey: string): string; overload;
    /// <summary>Formats the localized string with args (Format).</summary>
    function  Localize(const AKey: string; const AArgs: array of const): string; overload;
    /// <summary>Localized string of a key. ADefault if missing.</summary>
    function  LocalizeDef(const AKey, ADefault: string): string; overload;
    /// <summary>Formats the localized value (ADefault if missing) with args.</summary>
    function  LocalizeDef(const AKey, ADefault: string; const AArgs: array of const): string; overload;

    /// <summary>
    ///   Resolves a registered <c>resourcestring</c> address in the current language. The resolution order is
    ///   ① the <c>.lang</c> value of the registered key → ② (if unregistered or not in <c>.lang</c>) the compiled
    ///   original (<c>LoadResString</c>).
    /// </summary>
    /// <param name="ARes">Address obtained with <c>@resourceString</c>.</param>
    /// <returns>Translation, or (on fallback) the compiled Korean original.</returns>
    /// <remarks>
    ///   An unregistered address silently falls back to <c>LoadResString</c> (no regression even if the generator was
    ///   not run). A registered one without a <c>.lang</c> value falls back too, but is recorded for
    ///   <see cref="SetTrackMissingKeys"/> if missing key tracking is on: partial translation is normal operation, and
    ///   full verification is done with this tracking.
    /// </remarks>
    function  ResolveResString(ARes: PResStringRec): string;

    /// <summary>Whether a key exists.</summary>
    function  HasKey(const AKey: string): Boolean;
    /// <summary>Turns missing (untranslated) key collection on or off. When on, records references. Off by default.</summary>
    procedure SetTrackMissingKeys(AEnabled: Boolean);
    /// <summary>Collected missing keys (sorted).</summary>
    function  MissingKeys: TArray<string>;
    /// <summary>Exports collected missing keys to a file as 'key=' (a .lang seed).</summary>
    procedure ExportMissingKeys(const AFileName: string);
  end;

{$REGION 'backward-compat free functions (TLang.Instance 위임)'}
/// <summary>Returns (code, display name) pairs found in language files and per-language folders, sorted by code.</summary>
function AvailableLanguages: TArray<TPair<string, string>>;
/// <summary>Resolves an app's language setting value to an actual language code.</summary>
/// <param name="ASetting">Setting value: <c>auto</c> (or empty), <c>ko</c>, <c>en</c>, <c>qps</c> and so on.</param>
/// <returns>For <c>auto</c>, <c>ko</c> if the Windows display language is Korean, else <c>en</c>. Other values as is, in
/// lowercase.</returns>
function ResolveLanguage(const ASetting: string): string;
/// <summary>Returns the language code lumiStudio is set to on this PC ('en', 'ko', 'ja' ...), '' when it was never
/// chosen or lumiStudio was never run.</summary>
/// <remarks>Read from lumiStudio's options.json each time it is called.</remarks>
function StudioLanguage: string;
/// <summary>Shows a tool in the developer's language: the first of AOverride, the environment variable LUMI_LANG,
/// lumiStudio's language and the Windows display language. Returns nothing; see CurrentLangCode.</summary>
/// <remarks>For a tool that goes with lumiStudio, called once before its forms are made and after its texts are
/// registered. A language the tool has no texts of shows as 'en', and 'en' fills in for texts one language lacks
/// (unless Fallbacks was set). Warning: a change in lumiStudio is taken at the tool's next start.
/// <code>FollowStudioLanguage(GetEnvironmentVariable('MYTOOL_LANG'));</code></remarks>
procedure FollowStudioLanguage(const AOverride: string = '');
/// <summary>Reads the .lang of a language, replaces the dictionary and, on success, notifies observers.</summary>
/// <remarks>Warning: if there is no such file or the dictionary read is empty, the previous language is kept.</remarks>
procedure ChangeLanguage(const ALangCode: string);
/// <summary>Returns the current language's display name. Initially <c>ko</c>, updated by the <c>@lang</c> directive.</summary>
function CurrentLang: string;
/// <summary>Returns the currently applied language code. Initially <c>ko</c>.</summary>
function CurrentLangCode: string;
/// <summary>Saves the current dictionary sorted by key to a UTF-8 .lang file.</summary>
/// <remarks>Warning: the <c>@lang=ko</c> header of the exported file is fixed regardless of the current language.</remarks>
procedure ExportDefaultLang(const AFileName: string);
/// <summary>Tries to switch the language with the .lang file of the default language <c>ko</c>.</summary>
procedure InitLang;
/// <summary>Returns a JS snippet putting the keys' strings in <c>window._lang</c> and defining <c>window.SLang</c>.</summary>
function LangDictJs(const AKeys: array of string): string;
/// <summary>Returns the internal instance of the current dictionary for read-only use.</summary>
function LangMap: TDictionary<string, string>;
/// <summary>Merges non-empty translations of a .lang file into the dictionary; <c>@lang</c> updates the name.</summary>
procedure LoadLangFile(const AFileName: string);
/// <summary>
///   A library registers its own text (content of .lang files, included with <c>$embedstr</c>). Control text shows even
///   without language files in the app, and if the app has <c>data\lang</c>, its values win.
/// </summary>
procedure RegisterLangText(const ALangCode: string; const AEmbedded: string);
/// <summary>Registers a callback to call when a language switch succeeds.</summary>
/// <returns>Subscription handle to pass to <see cref="UnregisterLanguageObserver"/>.</returns>
function RegisterLanguageObserver(ACallback: TProc): Integer;
/// <summary>Removes a callback registration by subscription handle. An unregistered handle is ignored.</summary>
procedure UnregisterLanguageObserver(AId: Integer);
/// <summary>Returns the localized string of a key. Returns <c>[key]</c> if there is no key.</summary>
function SLang(const AKey: string): string; overload;
/// <summary>Applies format arguments to the string or <c>[key]</c>. On a format error, returns it unformatted.</summary>
function SLang(const AKey: string; const AArgs: array of const): string; overload;
/// <summary>Returns the localized string of a key. Returns <c>ADefault</c> if there is no key.</summary>
function SLangDef(const AKey, ADefault: string): string; overload;
/// <summary>Applies format arguments to the string or <c>ADefault</c>. On a format error, returns it unformatted.</summary>
function SLangDef(const AKey, ADefault: string; const AArgs: array of const): string; overload;
/// <summary>Returns whether the current dictionary has the given key.</summary>
function HasLangKey(const AKey: string): Boolean;
/// <summary>Sets whether to collect keys missing translation in <c>SLang</c> and registered <c>resourcestring</c> lookups.</summary>
/// <remarks>Keys already recorded remain even when collection is turned off.</remarks>
procedure SetTrackMissingKeys(AEnabled: Boolean);
/// <summary>Returns the collected untranslated keys without duplicates, sorted.</summary>
function MissingLangKeys: TArray<string>;
/// <summary>Saves the collected untranslated keys sorted, one <c>key=</c> per line, to a UTF-8 file.</summary>
procedure ExportMissingKeys(const AFileName: string);
{$ENDREGION}

{$REGION 'resourcestring 브리지 (SRes / RegisterLangStrings)'}
/// <summary>
///   Fills the <c>resourcestring</c> registration table of one unit (delegates to <see cref="TLang.RegisterResStrings"/>).
///   The generator makes each unit's initialization (usually <c>initialization</c>) call it.
/// </summary>
/// <param name="AUnitName">Registering unit name. Used as the final key prefix (<c>UnitName.identifier</c>).</param>
/// <param name="AItems">List of resourcestring address and identifier pairs of that unit.</param>
procedure RegisterLangStrings(const AUnitName: string; const AItems: array of TResStringItem);
/// <summary>
///   Removes those addresses from the table (delegates to <see cref="TLang.UnregisterResStrings"/>).
///   The generator makes each registering unit's <c>finalization</c> call it: if items remain after a BPL is unloaded,
///   strings of another module mapped at the same address are resolved with the wrong key.
/// </summary>
/// <param name="AItems">The same list as passed at registration.</param>
procedure UnregisterLangStrings(const AItems: array of TResStringItem);

/// <summary>
///   Resolves a <c>resourcestring</c> in the current language.
///   A <c>resourcestring</c> itself is a compile-time resource and cannot be changed at run time, so a detour is needed
///   that finds the key by address and asks the same store (<see cref="TLang"/>) as <see cref="SLang"/>
///   (the same structure as DevExpress <c>cxGetResourceString</c>). The RTL itself uses <c>PResStringRec</c> as
///   standard, like <c>LoadResString(@SW10VersionStr)</c>.
/// </summary>
/// <param name="ARes">Address obtained by putting <c>@</c> before the resourcestring, like <c>@SFileNotFound</c>.</param>
/// <returns>Translation of the registered key. The compiled original (<c>LoadResString</c>) for an unregistered address
/// or no translation.</returns>
/// <remarks>
///   Example: <c>raise EFileError.Create(SRes(@SFileNotFound, [AFileName]));</c>
/// </remarks>
function SRes(ARes: PResStringRec): string; overload;
/// <summary>Format-argument overload used instead of <c>Format(SRes(ARes), AArgs)</c>. Unformatted on error.</summary>
/// <param name="ARes">resourcestring address.</param>
/// <param name="AArgs">Format arguments.</param>
/// <returns>Formatted translation (or fallback original).</returns>
function SRes(ARes: PResStringRec; const AArgs: array of const): string; overload;
{$ENDREGION}

implementation

{$REGION 'uses'}
uses
  System.AppInfo,
  System.EncodingDetect,
  System.Json;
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

function StudioLanguage: string;
begin
  Result := '';
  var Folder := GetEnvironmentVariable('LOCALAPPDATA');
  if Folder = '' then
    Exit;
  var FileName := Folder + '\Lumi\lumiStudio\options.json';
  if not FileExists(FileName) then
    Exit;

  try
    var Options := TJsonBaseObject.ParseFromFile(FileName);
    try
      if (Options is TJsonObject) and TJsonObject(Options).Contains('language') then
        Result := LowerCase(Trim(TJsonObject(Options).S['language']));
    finally
      Options.Free;
    end;
  except
    { a file lumiStudio is writing, or one damaged: the tool starts in the next language in line }
    on Exception do
      Result := '';
  end;
end;

{ 'ja-JP' is 'ja'; the platform's only Portuguese is Brazil's, its only Chinese the simplified }
function DisplayLanguageCode: string;
begin
  var Name := LowerCase(OsDisplayLanguage) + '-';
  Result := Copy(Name, 1, Pos('-', Name) - 1);
  if Result = 'pt' then
    Result := 'pt-br'
  else if Result = 'zh' then
    Result := 'zh-cn'
  else if Result = '' then
    Result := 'en';
end;

procedure FollowStudioLanguage(const AOverride: string);
begin
  var Code := LowerCase(Trim(AOverride));
  if (Code = '') or (Code = 'auto') then
    Code := LowerCase(Trim(GetEnvironmentVariable('LUMI_LANG')));
  if Code = '' then
    Code := StudioLanguage;
  if Code = '' then
    Code := DisplayLanguageCode;

  if (Code <> 'ko') and (Length(TLang.Instance.Fallbacks) = 0) then
    TLang.Instance.Fallbacks := ['en'];
  ChangeLanguage(Code);
  { nothing of that language here: Change kept what was there }
  if not SameText(CurrentLangCode, Code) and (Code <> 'ko') then
    ChangeLanguage('en');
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
