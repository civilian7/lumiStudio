unit AppShell.Permissions;

/// <summary>
///   Screen permission model. Holds the permissions sent by the server and is asked per screen and action.
/// </summary>
/// <remarks>
///   <para>Warning: <b>this is UX, not security.</b> Hiding menus and locking buttons keeps people from pressing by
///   mistake; actual blocking is done by the server. The client binary is in the user's hands.</para>
///   <para>Warning: <b>without a provider everything is allowed.</b> For an app that does not use permissions, this unit
///   must be as if absent.</para>
///   <para>Warning: <b>does not use VCL</b>, so that permission judgments can be verified without forms. Breaking this
///   discipline makes tests require a GUI.</para>
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Standard screen actions.</summary>
  TPermissionAction = (
    paView,
    paCreate,
    paUpdate,
    paDelete,
    paPrint,
    paExport
  );
  /// <summary>Set of TPermissionAction.</summary>
  TPermissionActions = set of TPermissionAction;

  /// <summary>String conversion helper of TPermissionAction.</summary>
  TPermissionActionHelper = record helper for TPermissionAction
    /// <summary>Standard action names (<c>'view'</c>, <c>'delete'</c> …). The names exchanged with JSON.</summary>
    function ToString: string;
  end;

  /// <summary>Permission provider. The app moves the server response into this interface.</summary>
  /// <remarks>
  ///   Warning: <b>judgment must be O(1).</b> A command's <c>EnabledPredicate</c> is called on every idle once per
  ///   command: doing network, regex or linear search slows the whole app.
  /// </remarks>
  IPermissionProvider = interface
    ['{7B1E4C2A-9D53-4E6B-8F1A-2C7D5A9E4B30}']
    /// <summary>Whether a screen's standard action is allowed.</summary>
    function  IsAllowed(const AScreen: string; AAction: TPermissionAction): Boolean;
    /// <summary>Whether a business-specific (extension) key of a screen is allowed.</summary>
    /// <remarks>
    ///   Warning: if <c>AKey</c> is a standard action name (<c>'view'</c>, <c>'delete'</c> and so on), the extension
    ///   table is not looked at and the <see cref="IsAllowed"/> judgment answers: extension keys cannot override
    ///   reserved words.
    /// </remarks>
    function  IsAllowedEx(const AScreen, AKey: string): Boolean;
    /// <summary>Whether the permission table knows this screen (separate from whether it is actually allowed).</summary>
    function  KnowsScreen(const AScreen: string): Boolean;
    /// <summary>Revision of the permission document this provider holds. Used to decide whether to refresh.</summary>
    function  Revision: Int64;
  end;

  /// <summary>
  ///   Provider with the <b>control lock list</b> sent by the server: an <b>optional</b> extension point. The default
  ///   snapshot does not implement it (considered as having no lock list). The provider of the login standard does.
  /// </summary>
  IPermissionLocks = interface
    ['{3E8A6D21-5C4F-4B79-A0D2-9F1C7B3E6A58}']
    /// <summary>All names (controls, lock targets) tied to permissions <b>this user lacks</b> on that screen: no
/// duplicates.</summary>
    function  LockedNames(const AScreen: string): TArray<string>;
  end;

  /// <summary>Memory permission snapshot: the default implementation that holds standard JSON.</summary>
  TPermissionSnapshot = class(TInterfacedObject, IPermissionProvider)
  private
    FActions: TDictionary<string, TPermissionActions>;
    FExtras: TDictionary<string, Boolean>;
    FRevision: Int64;
    FUnknownScreenAllowed: Boolean;
    function  ExtraKey(const AScreen, AKey: string): string;
    function  NormScreen(const AScreen: string): string;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Grants a set of standard actions to a screen. Calling again for the same screen overwrites.</summary>
    procedure Grant(const AScreen: string; AActions: TPermissionActions);
    /// <summary>Sets directly whether a screen's extension key is allowed.</summary>
    procedure GrantEx(const AScreen, AKey: string; AValue: Boolean);

    /// <summary>Judges whether a screen's standard action is granted. For an unknown screen follows
    ///   <see cref="UnknownScreenAllowed"/>.</summary>
    function  IsAllowed(const AScreen: string; AAction: TPermissionAction): Boolean;
    /// <summary>Judges whether a screen's extension key is granted.</summary>
    /// <remarks>
    ///   Warning: if <c>AKey</c> is a standard action name, the extension table is not looked at and the standard
    ///   judgment answers.
    /// </remarks>
    function  IsAllowedEx(const AScreen, AKey: string): Boolean;
    /// <summary>Whether this screen is registered in the permission table (separate from whether it is actually
/// allowed).</summary>
    function  KnowsScreen(const AScreen: string): Boolean;
    /// <summary>Revision of this snapshot.</summary>
    function  Revision: Int64;

    /// <summary>Reads standard JSON and makes a provider. Does not let exceptions out on failure.</summary>
    /// <param name="AJson">Permission document.</param>
    /// <param name="AProvider">The provider made on success. <c>nil</c> on failure.</param>
    /// <param name="AError">Reason for failure.</param>
    /// <returns><c>True</c> if read.</returns>
    class function TryLoadFromJson(const AJson: string;
      out AProvider: IPermissionProvider; out AError: string): Boolean;

    /// <summary>Whether to allow screens not in the permission table. Default <c>False</c> (deny).</summary>
    /// <remarks>
    ///   Warning: the reason <c>True</c> is kept is deployment order: if a new screen is shipped to clients while the
    ///   server permission table is not yet updated, denial means nobody can use the screen.
    /// </remarks>
    property UnknownScreenAllowed: Boolean read FUnknownScreenAllowed
      write FUnknownScreenAllowed;
  end;

/// <summary>Standard action name to enumeration. <c>False</c> if not one of the six standard ones.</summary>
function  ParsePermissionAction(const AName: string;
  out AAction: TPermissionAction): Boolean;

/// <summary>Normalizes a screen code for comparison.</summary>
/// <remarks>
///   Warning: <b>the permission table and screen registry must use the same rule.</b> If only one side folds case, when
///   the server sends <c>'sales.order'</c> and the app registered <c>'SALES.ORDER'</c>, <b>the permissions disappear
///   entirely</b> and the cause is hard to find.
///   <para>So the rule is not copied in each place but <b>this one function</b> is called: <c>AppShell.Screens</c> uses
///   it too.</para>
/// </remarks>
function  NormScreenCode(const ACode: string): string;

/// <summary>The currently set provider. <c>nil</c> if not set, and that is normal.</summary>
function  Permissions: IPermissionProvider;

/// <summary>Swaps the provider.</summary>
/// <remarks>
///   Warning: <b>call only on the main thread.</b> Replacing an interface reference is not atomic and predicates are
///   evaluated in main thread idle. If the response was received in a worker, hand it over with
///   <c>TThread.Queue</c>.
/// </remarks>
procedure SetPermissions(const AProvider: IPermissionProvider);

/// <summary>Adds a handler to call when the permission provider changes (<see cref="SetPermissions"/>).</summary>
/// <param name="AProc">What to call after the change. Even if it raises an exception, other handlers continue to be
/// called (it is logged).</param>
/// <returns>Number used to remove it (from 0, not reused).</returns>
/// <remarks>
///   Warning: main thread only: the same rule as <see cref="SetPermissions"/>. Adding or removing inside a handler is
///   safe (that round runs on the list taken before the calls). An object holding a handler must remove it before it
///   goes away.
/// </remarks>
function  AddPermissionsListener(const AProc: TProc): Integer;

/// <summary>Removes the handler of that number. Does nothing for a number that does not exist.</summary>
procedure RemovePermissionsListener(AId: Integer);

/// <summary>
///   Names to lock on that screen. An empty array if there is no provider or it does not implement
///   <see cref="IPermissionLocks"/>.
/// </summary>
function  LockedNames(const AScreen: string): TArray<string>;

var
  /// <summary>
  ///   Catalog check hook: <c>(screen, permission name) → whether it is a permission the screen takes</c>. Default
  ///   <c>nil</c> (not checked). The login standard's catalog fills it in. Once filled, <c>Requires</c> and <c>Bind</c>
  ///   report permissions outside the catalog.
  /// </summary>
  DeclaredCheck: TFunc<string, string, Boolean>;

/// <summary>Whether a screen action is allowed. <c>True</c> if there is no provider.</summary>
function  Allowed(const AScreen: string; AAction: TPermissionAction): Boolean;

/// <summary>Whether a screen's business-specific action is allowed. <c>True</c> if there is no provider.</summary>
function  AllowedEx(const AScreen, AKey: string): Boolean;

/// <summary>Makes a predicate that <b>ANDs</b> the permission check with the existing condition.</summary>
/// <remarks>
///   Warning: <b>does not swallow the existing predicate.</b> It is normal for a command to already have a business
///   condition (only when a row is selected), and overwriting would silently lose that condition.
/// </remarks>
function  ComposeAllowed(const APrev: TFunc<Boolean>; const AScreen: string;
  AAction: TPermissionAction): TFunc<Boolean>;

/// <summary>Like <see cref="ComposeAllowed"/> but uses the extension key (<c>AKey</c>) judgment.</summary>
function  ComposeAllowedEx(const APrev: TFunc<Boolean>;
  const AScreen, AKey: string): TFunc<Boolean>;

resourcestring
  SAuthzText1 = '권한 변경 처리기가 예외를 냈습니다 (%s: %s)';
  SAuthzError = '권한 문서를 읽을 수 없습니다 — JSON 형식이 아닙니다.';
  SAuthzText2 = '권한 항목 %d 이 객체가 아니어서 건너뜁니다.';
  SAuthzText3 = '권한 항목 %d 에 screen 이 없어 건너뜁니다.';
  SAuthzText4 = '화면 %s 의 동작 목록에 문자열이 아닌 항목이 있어 건너뜁니다.';
  SAuthzText5 = '화면 %s 의 동작 "%s" 는 표준 동작이 아닙니다 — 무시합니다.';
  SAuthzText6 = '화면 %s 의 확장 키 "%s" 는 표준 동작명이라 무시합니다.';
  SAuthzText7 = '화면 %s 의 확장 키 "%s" 값이 참거짓이 아니어서 건너뜁니다.';

implementation

{$REGION 'uses'}
uses
  System.Json,
  System.JsonHelpers,
  System.Log,
  System.Lang;
{$ENDREGION}

const
  LOG_TAG = 'AUTHZ';

  ACTION_NAMES: array[TPermissionAction] of string = (
    'view', 'create', 'update', 'delete', 'print', 'export'
  );

type
  TListenerSlot = record
    Id: Integer;
    Proc: TProc;
  end;

var
  GProvider: IPermissionProvider = nil;
  GListeners: TList<TListenerSlot> = nil;
  GNextListenerId: Integer = 0;

{$REGION 'TPermissionActionHelper'}
function TPermissionActionHelper.ToString: string;
begin
  Result := ACTION_NAMES[Self];
end;
{$ENDREGION}

function ParsePermissionAction(const AName: string;
  out AAction: TPermissionAction): Boolean;
begin
  Result := False;
  for var LAction := Low(TPermissionAction) to High(TPermissionAction) do
  begin
    if SameText(ACTION_NAMES[LAction], AName) then
    begin
      AAction := LAction;
      Result := True;
      Exit;
    end;
  end;
end;

function NormScreenCode(const ACode: string): string;
begin
  { 화면코드는 대소문자를 가리지 않는다 — 서버 표기와 클라이언트 등록이 어긋나는 것이
    가장 흔한 실수인데, 그 때문에 권한이 통째로 사라지면 원인을 찾기 어렵다. }
  Result := UpperCase(ACode);
end;

function Permissions: IPermissionProvider;
begin
  Result := GProvider;
end;

procedure SetPermissions(const AProvider: IPermissionProvider);
begin
  GProvider := AProvider;

  if not Assigned(GListeners) or (GListeners.Count = 0) then
  begin
    Exit;
  end;

  { 부르기 전에 목록을 뜬다 — 처리기가 자기를 빼거나 남을 더해도 이 회차가 어긋나지 않는다.
    뺀 처리기는 아래에서 다시 확인해 부르지 않는다. }
  var LSnapshot := GListeners.ToArray;
  for var LSlot in LSnapshot do
  begin
    var LAlive := False;
    for var LNow in GListeners do
    begin
      if LNow.Id = LSlot.Id then
      begin
        LAlive := True;
        Break;
      end;
    end;

    if not LAlive then
    begin
      Continue;
    end;

    try
      LSlot.Proc();
    except
      on E: Exception do
      begin
        TLog.Instance.Error(SRes(@SAuthzText1, [E.ClassName, E.Message]), LOG_TAG);
      end;
    end;
  end;
end;

function AddPermissionsListener(const AProc: TProc): Integer;
begin
  if not Assigned(GListeners) then
  begin
    GListeners := TList<TListenerSlot>.Create;
  end;

  var LSlot: TListenerSlot;
  LSlot.Id := GNextListenerId;
  LSlot.Proc := AProc;
  Inc(GNextListenerId);
  GListeners.Add(LSlot);
  Result := LSlot.Id;
end;

procedure RemovePermissionsListener(AId: Integer);
begin
  if not Assigned(GListeners) then
  begin
    Exit;
  end;

  for var I := GListeners.Count - 1 downto 0 do
  begin
    if GListeners[I].Id = AId then
    begin
      GListeners.Delete(I);
    end;
  end;
end;

function Allowed(const AScreen: string; AAction: TPermissionAction): Boolean;
begin
  if not Assigned(GProvider) then
  begin
    Result := True;
    Exit;
  end;

  Result := GProvider.IsAllowed(AScreen, AAction);
end;

function LockedNames(const AScreen: string): TArray<string>;
begin
  Result := [];
  var LLocks: IPermissionLocks;
  if Assigned(GProvider) and Supports(GProvider, IPermissionLocks, LLocks) then
  begin
    Result := LLocks.LockedNames(AScreen);
  end;
end;

function AllowedEx(const AScreen, AKey: string): Boolean;
begin
  if not Assigned(GProvider) then
  begin
    Result := True;
    Exit;
  end;

  Result := GProvider.IsAllowedEx(AScreen, AKey);
end;

function ComposeAllowed(const APrev: TFunc<Boolean>; const AScreen: string;
  AAction: TPermissionAction): TFunc<Boolean>;
var
  { 주의: 클로저가 캡처하므로 var 블록이다 — 인라인 변수를 캡처하면 컴파일 에러가 난다. }
  LPrev: TFunc<Boolean>;
  LScreen: string;
  LAction: TPermissionAction;
begin
  LPrev := APrev;
  LScreen := AScreen;
  LAction := AAction;

  Result :=
    function: Boolean
    begin
      Result := Allowed(LScreen, LAction);
      if Result and Assigned(LPrev) then
      begin
        Result := LPrev();
      end;
    end;
end;

function ComposeAllowedEx(const APrev: TFunc<Boolean>;
  const AScreen, AKey: string): TFunc<Boolean>;
var
  LPrev: TFunc<Boolean>;
  LScreen: string;
  LKey: string;
begin
  LPrev := APrev;
  LScreen := AScreen;
  LKey := AKey;

  Result :=
    function: Boolean
    begin
      Result := AllowedEx(LScreen, LKey);
      if Result and Assigned(LPrev) then
      begin
        Result := LPrev();
      end;
    end;
end;

{$REGION 'TPermissionSnapshot'}
constructor TPermissionSnapshot.Create;
begin
  inherited Create;
  FActions := TDictionary<string, TPermissionActions>.Create;
  FExtras := TDictionary<string, Boolean>.Create;
  FUnknownScreenAllowed := False;
end;

destructor TPermissionSnapshot.Destroy;
begin
  FreeAndNil(FExtras);
  FreeAndNil(FActions);
  inherited;
end;

function TPermissionSnapshot.ExtraKey(const AScreen, AKey: string): string;
begin
  Result := NormScreen(AScreen) + '#' + LowerCase(AKey);
end;

procedure TPermissionSnapshot.Grant(const AScreen: string;
  AActions: TPermissionActions);
begin
  FActions.AddOrSetValue(NormScreen(AScreen), AActions);
end;

procedure TPermissionSnapshot.GrantEx(const AScreen, AKey: string;
  AValue: Boolean);
begin
  FExtras.AddOrSetValue(ExtraKey(AScreen, AKey), AValue);
end;

function TPermissionSnapshot.IsAllowed(const AScreen: string;
  AAction: TPermissionAction): Boolean;
var
  LActions: TPermissionActions;
begin
  if FActions.TryGetValue(NormScreen(AScreen), LActions) then
  begin
    Result := AAction in LActions;
    Exit;
  end;

  Result := FUnknownScreenAllowed;
end;

function TPermissionSnapshot.IsAllowedEx(const AScreen, AKey: string): Boolean;
var
  LValue: Boolean;
begin
  { 주의: 표준 동작명은 예약어다 — 'delete' 라는 확장 키를 서버가 보내와도 표준 판정이 이긴다.
    두 곳에서 다른 답이 나오면 어느 쪽이 맞는지 아무도 알 수 없다. }
  var LAction: TPermissionAction;
  if ParsePermissionAction(AKey, LAction) then
  begin
    Result := IsAllowed(AScreen, LAction);
    Exit;
  end;

  if FExtras.TryGetValue(ExtraKey(AScreen, AKey), LValue) then
  begin
    Result := LValue;
    Exit;
  end;

  { 확장 키는 없으면 거부다 — 화면 자체를 모르는 것과 달리, 키가 없다는 것은 그 동작을
    부여하지 않았다는 뜻이다. }
  Result := False;
end;

function TPermissionSnapshot.KnowsScreen(const AScreen: string): Boolean;
begin
  Result := FActions.ContainsKey(NormScreen(AScreen));
end;

function TPermissionSnapshot.NormScreen(const AScreen: string): string;
begin
  Result := NormScreenCode(AScreen);
end;

function TPermissionSnapshot.Revision: Int64;
begin
  Result := FRevision;
end;

class function TPermissionSnapshot.TryLoadFromJson(const AJson: string;
  out AProvider: IPermissionProvider; out AError: string): Boolean;
begin
  AProvider := nil;
  AError := '';
  Result := False;

  var LRoot := TJsonHelper.TryParseObj(AJson);
  if not Assigned(LRoot) then
  begin
    AError := SRes(@SAuthzError);
    TLog.Instance.Warn(AError, LOG_TAG);
    Exit;
  end;

  try
    var LSnap := TPermissionSnapshot.Create;
    { 주의: 인터페이스로 먼저 잡는다 — 아래에서 예외가 나도 참조 카운트가 해제해 준다.
      객체 참조와 인터페이스 참조를 섞으면 이중 해제가 된다. }
    var LProvider: IPermissionProvider := LSnap;

    LSnap.FRevision := LRoot.Long('revision', 0);
    LSnap.UnknownScreenAllowed :=
      SameText(LRoot.Str('unknownScreen', 'deny'), 'allow');

    var LScreens := LRoot.PathArr('screens');
    if Assigned(LScreens) then
    begin
      for var I := 0 to LScreens.Count - 1 do
      begin
        { 주의: .O[I] 는 타입이 안 맞으면 EJsonCastException 을 던진다(Json.pas:3255~3267) —
          이 메서드는 「예외를 내보내지 않는다」고 문서화돼 있으므로(위 TryLoadFromJson
          summary) try..except 대신 타입을 먼저 물어 이상한 항목을 건너뛴다. }
        if LScreens.Types[I] <> jdtObject then
        begin
          TLog.Instance.Warn(SRes(@SAuthzText2, [I]), LOG_TAG);
          Continue;
        end;

        var LItem := LScreens.O[I];
        var LScreen := LItem.Str('screen', '');
        if LScreen = '' then
        begin
          TLog.Instance.Warn(SRes(@SAuthzText3, [I]), LOG_TAG);
          Continue;
        end;

        var LActions: TPermissionActions := [];
        var LArr := LItem.PathArr('actions');
        if Assigned(LArr) then
        begin
          for var J := 0 to LArr.Count - 1 do
          begin
            { 주의: .S[J] 는 객체·배열 항목에서 EJsonCastException 을 던진다 — 같은 이유로
              먼저 타입을 본다. }
            if LArr.Types[J] in [jdtObject, jdtArray] then
            begin
              TLog.Instance.Warn(
                SRes(@SAuthzText4, [LScreen]),
                LOG_TAG);
              Continue;
            end;

            var LName := LArr.S[J];
            var LAction: TPermissionAction;
            if ParsePermissionAction(LName, LAction) then
            begin
              Include(LActions, LAction);
            end
            else
            begin
              TLog.Instance.Warn(
                SRes(@SAuthzText5, [LScreen, LName]), LOG_TAG);
            end;
          end;
        end;

        LSnap.Grant(LScreen, LActions);

        var LExtra := LItem.PathObj('extra');
        if Assigned(LExtra) then
        begin
          for var LPair in LExtra do
          begin
            var LKey := LPair.Name;
            var LDummy: TPermissionAction;
            if ParsePermissionAction(LKey, LDummy) then
            begin
              { 주의: 이 가드의 값은 진단이다 — 동작은 IsAllowedEx 가 보장한다(표준 동작명을
                받으면 FExtras 를 보지 않고 표준 판정으로 답한다). 여기서 걸러 내지 않아도
                죽은 항목이 FExtras 에 하나 남을 뿐 판정은 달라지지 않는다. 남겨 두는
                이유는 서버가 잘못된 권한 문서를 보냈다는 것을 운영자가 알 수 있는
                유일한 자리이기 때문이다.
                주의: 그래서 이 가드에는 테스트가 없다 — 관측 가능한 효과가 로그뿐이라,
                검증하려면 로그 캡처 장치를 프로덕션 코드에 넣어야 한다. 동작 쪽은
                ExtraKey_StandardActionName_UsesStandardJudgement 가 지킨다. }
              TLog.Instance.Warn(
                SRes(@SAuthzText6, [LScreen, LKey]), LOG_TAG);
              Continue;
            end;

            { 주의: .BoolValue 도 객체·배열 값에서 EJsonCastException 을 던진다 — 같은 처방. }
            if LPair.Value.Typ in [jdtObject, jdtArray] then
            begin
              TLog.Instance.Warn(
                SRes(@SAuthzText7, [LScreen, LKey]), LOG_TAG);
              Continue;
            end;

            LSnap.GrantEx(LScreen, LKey, LPair.Value.BoolValue);
          end;
        end
        else
        if LItem.Types['extra'] = jdtArray then
        begin
          { 배열 꼴 — 「준 키 목록」이다. 이 공급자는 없는 키를 이미 거부하므로 목록의 키만 허용으로 적는다. }
          var LList := LItem.A['extra'];
          for var LIdx := 0 to LList.Count - 1 do
          begin
            var LDummy: TPermissionAction;
            if (LList.Types[LIdx] = jdtString) and not ParsePermissionAction(LList.S[LIdx], LDummy) then
            begin
              LSnap.GrantEx(LScreen, LList.S[LIdx], True);
            end;
          end;
        end;
      end;
    end;

    AProvider := LProvider;
    Result := True;
  finally
    LRoot.Free;
  end;
end;
{$ENDREGION}

var
  PermissionsResStrings: array[0..7] of TResStringItem;

initialization
  PermissionsResStrings[0].Res := @SAuthzText1; PermissionsResStrings[0].Name := 'SAuthzText1';
  PermissionsResStrings[1].Res := @SAuthzError; PermissionsResStrings[1].Name := 'SAuthzError';
  PermissionsResStrings[2].Res := @SAuthzText2; PermissionsResStrings[2].Name := 'SAuthzText2';
  PermissionsResStrings[3].Res := @SAuthzText3; PermissionsResStrings[3].Name := 'SAuthzText3';
  PermissionsResStrings[4].Res := @SAuthzText4; PermissionsResStrings[4].Name := 'SAuthzText4';
  PermissionsResStrings[5].Res := @SAuthzText5; PermissionsResStrings[5].Name := 'SAuthzText5';
  PermissionsResStrings[6].Res := @SAuthzText6; PermissionsResStrings[6].Name := 'SAuthzText6';
  PermissionsResStrings[7].Res := @SAuthzText7; PermissionsResStrings[7].Name := 'SAuthzText7';
  RegisterLangStrings('AppShell.Permissions', PermissionsResStrings);

finalization
  UnregisterLangStrings(PermissionsResStrings);
  FreeAndNil(GListeners);

end.
