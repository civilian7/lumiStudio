unit AppShell.Permissions;

/// <summary>
///   화면 권한 모델. 서버가 내려준 권한을 담고, 화면·동작 단위로 묻는다.
/// </summary>
/// <remarks>
///   <para>주의: <b>이것은 보안이 아니라 UX다.</b> 메뉴를 숨기고 버튼을 잠그는 것은 실수로
///   누르지 않게 하는 것이고, 실제 차단은 서버가 한다. 클라이언트 바이너리는 사용자
///   손에 있다.</para>
///   <para>주의: <b>공급자가 없으면 전부 허용한다.</b> 권한을 쓰지 않는 앱에게 이 유닛은
///   없는 것과 같아야 한다.</para>
///   <para>주의: <b>VCL 을 uses 하지 않는다</b> — 권한 판정을 폼 없이 검증할 수 있게 두기
///   위해서다. 이 규율이 깨지면 테스트가 GUI 를 요구하게 된다.</para>
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>표준 화면 동작.</summary>
  TPermissionAction = (
    paView,
    paCreate,
    paUpdate,
    paDelete,
    paPrint,
    paExport
  );
  /// <summary>TPermissionAction 의 집합.</summary>
  TPermissionActions = set of TPermissionAction;

  /// <summary>TPermissionAction 의 문자열 변환 헬퍼.</summary>
  TPermissionActionHelper = record helper for TPermissionAction
    /// <summary>표준 동작명(<c>'view'</c>·<c>'delete'</c> …). JSON 과 오가는 이름이다.</summary>
    function ToString: string;
  end;

  /// <summary>권한 공급자. 앱이 서버 응답을 이 인터페이스로 옮긴다.</summary>
  /// <remarks>
  ///   주의: <b>판정은 O(1)이어야 한다.</b> 명령의 <c>EnabledPredicate</c> 가 유휴마다 명령
  ///   수만큼 부른다 — 네트워크·정규식·선형 탐색을 하면 앱 전체가 느려진다.
  /// </remarks>
  IPermissionProvider = interface
    ['{7B1E4C2A-9D53-4E6B-8F1A-2C7D5A9E4B30}']
    /// <summary>화면·표준 동작이 허용되는가.</summary>
    function  IsAllowed(const AScreen: string; AAction: TPermissionAction): Boolean;
    /// <summary>화면의 업무 고유(확장) 키가 허용되는가.</summary>
    /// <remarks>
    ///   주의: <c>AKey</c> 가 표준 동작명(<c>'view'</c>·<c>'delete'</c> 등)이면 확장 표를 보지
    ///   않고 <see cref="IsAllowed"/> 판정으로 답한다 — 확장 키는 예약어를 덮어쓸 수 없다.
    /// </remarks>
    function  IsAllowedEx(const AScreen, AKey: string): Boolean;
    /// <summary>권한표가 이 화면을 알고 있는가(실제 허용 여부와는 별개).</summary>
    function  KnowsScreen(const AScreen: string): Boolean;
    /// <summary>이 공급자가 담은 권한 문서의 리비전. 갱신 여부 판단에 쓴다.</summary>
    function  Revision: Int64;
  end;

  /// <summary>
  ///   서버가 내려준 <b>컨트롤 잠금 목록</b>을 가진 공급자 — <b>선택</b> 확장점이다. 기본 스냅샷은 구현하지 않는다
  ///   (잠금 목록이 없는 것으로 본다). 로그인 표준의 공급자가 구현한다.
  /// </summary>
  IPermissionLocks = interface
    ['{3E8A6D21-5C4F-4B79-A0D2-9F1C7B3E6A58}']
    /// <summary>그 화면에서 <b>이 사용자에게 없는 권한</b>에 딸린 이름(컨트롤·잠금 대상) 전부 — 겹침 없음.</summary>
    function  LockedNames(const AScreen: string): TArray<string>;
  end;

  /// <summary>메모리 권한 스냅샷 — 표준 JSON 을 담는 기본 구현.</summary>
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

    /// <summary>화면에 표준 동작 집합을 부여한다. 같은 화면을 다시 부르면 덮어쓴다.</summary>
    procedure Grant(const AScreen: string; AActions: TPermissionActions);
    /// <summary>화면의 확장 키에 허용 여부를 직접 지정한다.</summary>
    procedure GrantEx(const AScreen, AKey: string; AValue: Boolean);

    /// <summary>화면·표준 동작이 부여됐는지 판정한다. 모르는 화면이면
    ///   <see cref="UnknownScreenAllowed"/> 를 따른다.</summary>
    function  IsAllowed(const AScreen: string; AAction: TPermissionAction): Boolean;
    /// <summary>화면의 확장 키가 부여됐는지 판정한다.</summary>
    /// <remarks>
    ///   주의: <c>AKey</c> 가 표준 동작명이면 확장 표를 보지 않고 표준 판정으로 답한다.
    /// </remarks>
    function  IsAllowedEx(const AScreen, AKey: string): Boolean;
    /// <summary>권한표에 이 화면이 등록돼 있는가(실제 허용 여부와는 별개).</summary>
    function  KnowsScreen(const AScreen: string): Boolean;
    /// <summary>이 스냅샷의 리비전.</summary>
    function  Revision: Int64;

    /// <summary>표준 JSON 을 읽어 공급자를 만든다. 실패해도 예외를 내보내지 않는다.</summary>
    /// <param name="AJson">권한 문서.</param>
    /// <param name="AProvider">성공 시 만들어진 공급자. 실패하면 <c>nil</c>.</param>
    /// <param name="AError">실패 사유.</param>
    /// <returns>읽었으면 <c>True</c>.</returns>
    class function TryLoadFromJson(const AJson: string;
      out AProvider: IPermissionProvider; out AError: string): Boolean;

    /// <summary>권한표에 없는 화면을 허용할지. 기본 <c>False</c>(거부).</summary>
    /// <remarks>
    ///   주의: <c>True</c> 를 남겨 둔 이유는 배포 순서다 — 클라이언트에 새 화면을 내보냈는데
    ///   서버 권한표가 아직 갱신 전이면 거부에서는 아무도 그 화면을 못 쓴다.
    /// </remarks>
    property UnknownScreenAllowed: Boolean read FUnknownScreenAllowed
      write FUnknownScreenAllowed;
  end;

/// <summary>표준 동작명을 열거형으로. 표준 6개가 아니면 <c>False</c>.</summary>
function  ParsePermissionAction(const AName: string;
  out AAction: TPermissionAction): Boolean;

/// <summary>화면코드를 비교용으로 정규화한다.</summary>
/// <remarks>
///   주의: <b>권한표와 화면 레지스트리가 같은 규칙을 써야 한다.</b> 한쪽만 대소문자를 접으면
///   서버가 <c>'sales.order'</c> 로 보내고 앱이 <c>'SALES.ORDER'</c> 로 등록했을 때
///   <b>권한이 통째로 사라지고</b> 원인을 찾기 어렵다.
///   <para>그래서 규칙을 각자 복사해 두지 않고 <b>이 함수 하나</b>를 부른다 —
///   <c>AppShell.Screens</c> 도 이것을 쓴다.</para>
/// </remarks>
function  NormScreenCode(const ACode: string): string;

/// <summary>지금 설정된 공급자. 설정하지 않았으면 <c>nil</c> 이며 그것이 정상이다.</summary>
function  Permissions: IPermissionProvider;

/// <summary>공급자를 갈아 끼운다.</summary>
/// <remarks>
///   주의: <b>메인 스레드에서만 부른다.</b> 인터페이스 참조 교체는 원자적이지 않고
///   predicate 는 메인 스레드 유휴에서 평가된다. 워커에서 응답을 받았다면
///   <c>TThread.Queue</c> 로 넘긴다.
/// </remarks>
procedure SetPermissions(const AProvider: IPermissionProvider);

/// <summary>권한 공급자가 바뀔 때(<see cref="SetPermissions"/>) 부를 처리기를 더한다.</summary>
/// <param name="AProc">바뀐 뒤 부를 것. 예외를 내도 다른 처리기는 계속 불린다(로그에 남는다).</param>
/// <returns>뺄 때 쓰는 번호(0 부터, 다시 쓰지 않는다).</returns>
/// <remarks>
///   주의: 메인 스레드 전용이다 — <see cref="SetPermissions"/> 와 같은 규칙. 처리기 안에서 더하거나 빼도 안전하다
///   (그 회차는 부르기 전에 뜬 목록으로 돈다). 처리기를 쥔 객체는 사라지기 전에 반드시 뺀다.
/// </remarks>
function  AddPermissionsListener(const AProc: TProc): Integer;

/// <summary>그 번호의 처리기를 뺀다. 없는 번호면 아무 일도 하지 않는다.</summary>
procedure RemovePermissionsListener(AId: Integer);

/// <summary>
///   그 화면에서 잠글 이름. 공급자가 없거나 <see cref="IPermissionLocks"/> 를 구현하지 않으면 빈 배열.
/// </summary>
function  LockedNames(const AScreen: string): TArray<string>;

var
  /// <summary>
  ///   카탈로그 검사 훅 — <c>(화면, 권한 이름) → 그 화면이 받는 권한인가</c>. 기본 <c>nil</c>(검사하지 않는다).
  ///   로그인 표준의 카탈로그가 채운다. 채워지면 <c>Requires</c>·<c>Bind</c> 가 카탈로그 밖 권한을 알린다.
  /// </summary>
  DeclaredCheck: TFunc<string, string, Boolean>;

/// <summary>화면·동작이 허용되는가. 공급자가 없으면 <c>True</c>.</summary>
function  Allowed(const AScreen: string; AAction: TPermissionAction): Boolean;

/// <summary>화면의 업무 고유 동작이 허용되는가. 공급자가 없으면 <c>True</c>.</summary>
function  AllowedEx(const AScreen, AKey: string): Boolean;

/// <summary>권한 검사를 기존 조건과 <b>AND 로 엮은</b> 조건자를 만든다.</summary>
/// <remarks>
///   주의: <b>기존 조건자를 삼키지 않는다.</b> 명령에 업무 조건(선택된 행이 있을 때만)이
///   이미 걸려 있는 것이 정상이고, 덮어쓰면 그 조건이 조용히 사라진다.
/// </remarks>
function  ComposeAllowed(const APrev: TFunc<Boolean>; const AScreen: string;
  AAction: TPermissionAction): TFunc<Boolean>;

/// <summary><see cref="ComposeAllowed"/> 와 같되 확장 키(<c>AKey</c>) 판정을 쓴다.</summary>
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
