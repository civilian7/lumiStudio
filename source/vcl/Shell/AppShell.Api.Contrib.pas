/// <summary>
///   기여 표식과 알림 목록 — 확장이 셸에 넣은 것을 되돌리고, 셸이 구독자에게 알리는 공통 틀.
/// </summary>
/// <remarks>
///   <para>셸 서비스의 <c>Add…</c> 는 모두 <c>IContribution</c> 을 돌려준다. 표식에는 <b>지금 확장의 ID</b>
///   (<c>TAddOnScope.Current</c>)가 붙고, 확장을 내릴 때 셸이 <c>TContributionList.RevokeOwner</c> 로
///   그 확장의 것만 <b>넣은 역순으로</b> 걷는다.</para>
///   <para>알림은 IDE ToolsAPI 모양이다: <c>AddNotifier(N): Integer</c> / <c>RemoveNotifier(Index)</c>.
///   구독자 하나가 예외를 내도 나머지는 알림을 받는다. 구독에도 그때의 확장 ID 가 붙어, 확장을 내릴 때 셸이
///   <c>TNotifierListBase.RemoveOwnerEverywhere</c> 로 그 확장의 구독을 모든 목록에서 뺀다.</para>
///   <para>주의: 메인 스레드 전용이다 — 잠금이 없다.</para>
/// </remarks>
unit AppShell.Api.Contrib;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>
  ///   셸에 넣은 것 하나(명령·메뉴 항목·판·상태 패널·러너 …)의 표식. <c>Revoke</c> 로 되돌린다.
  /// </summary>
  /// <remarks>
  ///   주의: 표식을 놓아도(참조 0) 되돌려지지 <b>않는다</b>. 기여는 <c>Revoke</c> 를 부르거나 셸이 그 확장을
  ///   내릴 때까지 산다 — <c>initialization</c> 에서 결과를 버려도 등록이 사라지지 않게 하려는 것이다.
  /// </remarks>
  IContribution = interface
    ['{5891C8E9-6F4B-439F-8C18-3194DCC61E79}']
    /// <summary>되돌린다. 두 번째부터는 아무 일도 하지 않는다.</summary>
    procedure Revoke;
    /// <summary>넣은 확장의 ID. 셸이나 앱이 넣었으면 빈 문자열.</summary>
    function  OwnerId: string;
    /// <summary>이미 되돌렸는가.</summary>
    function  Revoked: Boolean;
  end;

  /// <summary>
  ///   기본 기여 표식 — 되돌릴 때 부를 프로시저를 들고 있다. 서비스 구현이 만들어 돌려준다.
  /// </summary>
  TContribution = class(TInterfacedObject, IContribution)
  strict private
    FOwnerId: string;
    FRevoke: TProc;
    FRevoked: Boolean;
  public
    /// <summary>지금 확장(<c>TAddOnScope.Current</c>)을 주인으로 만든다.</summary>
    /// <param name="ARevoke">되돌릴 때 한 번 부를 것. nil 이면 표시만 바꾼다.</param>
    constructor Create(const ARevoke: TProc); overload;
    /// <summary>주인을 지정해 만든다.</summary>
    /// <param name="AOwnerId">주인 확장 ID. 빈 문자열이면 셸·앱.</param>
    /// <param name="ARevoke">되돌릴 때 한 번 부를 것.</param>
    constructor Create(const AOwnerId: string; const ARevoke: TProc); overload;

    /// <summary>
    ///   되돌린다. 되돌림 프로시저를 먼저 놓고 부르므로, 그것이 다시 <c>Revoke</c> 를 불러도 한 번만 돈다.
    /// </summary>
    procedure Revoke;
    /// <summary>주인 확장 ID.</summary>
    function  OwnerId: string;
    /// <summary>이미 되돌렸는가.</summary>
    function  Revoked: Boolean;
  end;

  /// <summary>
  ///   지금 셸에 무엇인가를 넣고 있는 확장 — 셸이 확장의 <c>Initialize</c> 를 부르는 동안 쌓는다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>Enter</c> 와 <c>Leave</c> 는 짝으로 <c>try..finally</c> 안에서 부른다. 짝이 어긋나면 그 뒤의
  ///   기여가 엉뚱한 확장에 붙어, 그 확장을 내릴 때 남의 것이 함께 걷힌다.
  /// </remarks>
  TAddOnScope = record
  public
    /// <summary>확장 문맥에 들어간다(겹쳐 들어갈 수 있다).</summary>
    class procedure Enter(const AOwnerId: string); static;
    /// <summary>가장 안쪽 문맥에서 나온다. 문맥 밖이면 아무 일도 하지 않는다.</summary>
    class procedure Leave; static;
    /// <summary>가장 안쪽 확장의 ID. 문맥 밖이면 빈 문자열(셸·앱).</summary>
    class function  Current: string; static;
    /// <summary>겹친 깊이.</summary>
    class function  Depth: Integer; static;
  end;

  /// <summary>
  ///   셸이 받은 기여 표식 목록. 확장마다 넣은 역순으로 되돌린다.
  /// </summary>
  TContributionList = class
  strict private
    FItems: TList<IContribution>;
    // 주의: 인스턴스 필드 뒤에 둔다 — class var 뒤에 적은 필드는 같은 구역에서 모두 클래스 변수가 된다.
    class var FDefault: TContributionList;
    procedure Prune;
    function  RevokeWhere(const AOwnerId: string; AAll: Boolean): Integer;
  public
    constructor Create;
    /// <summary>남은 기여를 모두 되돌리고 해제한다.</summary>
    destructor Destroy; override;

    /// <summary>표식을 넣고 그대로 돌려준다(서비스가 <c>Result := List.Add(…)</c> 로 쓴다).</summary>
    function  Add(const AContribution: IContribution): IContribution;
    /// <summary>아직 되돌리지 않은 표식 수.</summary>
    function  Count: Integer;
    /// <summary>그 확장의 되돌리지 않은 표식 수(대소문자 무시).</summary>
    function  CountOf(const AOwnerId: string): Integer;
    /// <summary>
    ///   그 확장의 표식을 넣은 역순으로 되돌리고 목록에서 뺀다. 되돌림 하나가 예외를 내도 나머지는 계속한다.
    /// </summary>
    /// <returns>되돌린 수.</returns>
    function  RevokeOwner(const AOwnerId: string): Integer;
    /// <summary>모든 표식을 넣은 역순으로 되돌린다.</summary>
    function  RevokeAll: Integer;
    /// <summary>
    ///   확장이 넣은 표식을 셸의 목록(<see cref="Default"/>)에 넣고 그대로 돌려준다 — 셸 본체가 아닌 곳의 서비스
    ///   (업무 셸이 꽂는 실행·권한·웹 화면 서비스)가 <c>Result := TContributionList.Track(…)</c> 로 쓴다.
    /// </summary>
    /// <remarks>
    ///   주의: 넣지 않으면 확장을 내려도 그 표식이 걷히지 않는다 — 서비스가 확장의 코드(러너·싱크·op 처리기)를 쥔 채로
    ///   남았다가, 서비스가 풀릴 때 내려간 BPL 의 코드를 불러 AV 가 난다.
    ///   주의: 앱·셸이 넣은 표식(주인 없음)은 넣지 않는다 — 셸이 목록을 걷을 때는 그 서비스가 이미 풀렸을 수 있다.
    ///   그것들은 넣은 쪽이 스스로 되돌린다.
    /// </remarks>
    class function Track(const AContribution: IContribution): IContribution; static;
    /// <summary>셸의 기여 목록 — 셸 문맥이 만들 때 정하고 풀 때 비운다. 셸이 없으면 nil.</summary>
    class property Default: TContributionList read FDefault write FDefault;
  end;

  /// <summary>
  ///   알림 받는 쪽의 뿌리. 셸의 알림 인터페이스(<c>ISC…Notifier</c>)는 모두 이것을 상속한다.
  /// </summary>
  INotifier = interface
    ['{946E9438-4BFE-471E-98B0-76F755D9CB09}']
    /// <summary>
    ///   알림을 보내던 서비스가 사라진다. 받는 쪽은 들고 있던 서비스 참조와 구독 번호를 놓는다
    ///   (이 뒤로 <c>RemoveNotifier</c> 를 부를 필요가 없다).
    /// </summary>
    procedure Destroyed;
  end;

  /// <summary>구독자 예외를 넘겨받는 처리기.</summary>
  TNotifierErrorProc = reference to procedure(E: Exception);

  /// <summary>
  ///   알림 목록의 제네릭이 아닌 바탕 — 예외 처리를 한 번만 컴파일되는 자리에 둔다.
  /// </summary>
  TNotifierListBase = class
  strict private
    FErrorCount: Integer;
    FOnError: TNotifierErrorProc;
  protected
    /// <summary>구독자 하나의 예외를 처리한다 — <c>OnError</c> 가 있으면 넘기고, 없으면 로그에 남긴다.</summary>
    procedure HandleError(E: Exception);
  public
    /// <summary>목록을 만들고 프로세스의 목록 표에 올린다.</summary>
    constructor Create;
    /// <summary>목록 표에서 내린다.</summary>
    destructor Destroy; override;
    /// <summary>그 확장이 넣은 구독을 모두 뺀다(<c>Destroyed</c> 는 부르지 않는다).</summary>
    /// <param name="AOwnerId">확장 ID. 빈 문자열이면 아무것도 빼지 않는다(셸·앱의 구독).</param>
    /// <returns>뺀 수.</returns>
    function  RemoveOwner(const AOwnerId: string): Integer; virtual; abstract;
    /// <summary>
    ///   살아 있는 모든 알림 목록에서 그 확장의 구독을 뺀다 — 확장 관리자가 확장을 내릴 때 부른다.
    /// </summary>
    /// <returns>뺀 수.</returns>
    class function RemoveOwnerEverywhere(const AOwnerId: string): Integer; static;
    /// <summary>지금까지 구독자가 낸 예외 수(진단·시험용).</summary>
    property ErrorCount: Integer read FErrorCount;
    /// <summary>구독자 예외 처리기. 비우면 <c>Log</c> 에 오류로 남긴다.</summary>
    property OnError: TNotifierErrorProc read FOnError write FOnError;
  end;

  /// <summary>
  ///   ToolsAPI 모양의 알림 목록 — 번호로 넣고 빼며, 알림 도중에 넣거나 빼도 안전하다.
  /// </summary>
  /// <remarks>
  ///   <para>번호는 다시 쓰지 않는다. 뺀 번호로 <c>Remove</c> 를 또 불러도 남의 구독이 빠지지 않는다.</para>
  ///   <para>주의: 알림 도중에 뺀 구독자는 <b>그 회차에서도</b> 더 받지 않는다. 알림 도중에 넣은 구독자는 다음
  ///   회차부터 받는다.</para>
  /// </remarks>
  TNotifierList<T: INotifier> = class(TNotifierListBase)
  public type
    /// <summary>구독자 하나에게 할 일.</summary>
    TNotifyProc = reference to procedure(const ANotifier: T);
  strict private type
    TSlot = record
      Index: Integer;
      Notifier: T;
      Alive: Boolean;
      Owner: string;
    end;
  strict private
    FDepth: Integer;
    FNextIndex: Integer;
    FSlots: TList<TSlot>;
    procedure Compact;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>구독자를 넣고 번호를 돌려준다(0 부터, 다시 쓰지 않는다). 지금 확장(<c>TAddOnScope.Current</c>)이 주인이 된다.</summary>
    function  Add(const ANotifier: T): Integer;
    /// <summary>그 번호의 구독자를 뺀다. 없는 번호면 아무 일도 하지 않는다.</summary>
    procedure Remove(AIndex: Integer);
    /// <summary>살아 있는 구독자 수.</summary>
    function  Count: Integer;
    /// <summary>
    ///   살아 있는 구독자마다 <c>AProc</c> 를 부른다. 구독자 하나의 예외는 <c>HandleError</c> 로 보내고 계속한다.
    /// </summary>
    procedure Notify(const AProc: TNotifyProc);
    /// <summary>모든 구독자에게 <c>Destroyed</c> 를 알리고 목록을 비운다(서비스가 사라질 때).</summary>
    procedure DestroyAll;
    /// <summary>그 확장이 넣은 구독을 모두 뺀다.</summary>
    function  RemoveOwner(const AOwnerId: string): Integer; override;
  end;

resourcestring
  SShellApiContribText1 = 'Shell: 기여를 되돌리다 예외 (%s: %s)';
  SShellApiContribText2 = 'Shell: 알림 구독자가 예외를 냈다 (%s: %s)';

implementation

{$REGION 'uses'}
uses
  System.Log,
  System.Lang;
{$ENDREGION}

const
  LOG_TAG = 'SHELL';

var
  GScope: TList<string> = nil;
  GNotifierLists: TList<TNotifierListBase> = nil;

{$REGION 'TContribution'}

constructor TContribution.Create(const ARevoke: TProc);
begin
  Create(TAddOnScope.Current, ARevoke);
end;

constructor TContribution.Create(const AOwnerId: string; const ARevoke: TProc);
begin
  inherited Create;
  FOwnerId := AOwnerId;
  FRevoke := ARevoke;
end;

procedure TContribution.Revoke;
begin
  if FRevoked then
  begin
    Exit;
  end;

  FRevoked := True;

  { 주의: 프로시저를 먼저 놓는다 — 확장 모듈의 코드를 붙든 클로저가 남으면 그 BPL 을 내린 뒤 이 표식이
    풀릴 때 사라진 코드를 부른다. }
  var LProc := FRevoke;
  FRevoke := nil;
  if Assigned(LProc) then
  begin
    LProc();
  end;
end;

function TContribution.OwnerId: string;
begin
  Result := FOwnerId;
end;

function TContribution.Revoked: Boolean;
begin
  Result := FRevoked;
end;

{$ENDREGION}

{$REGION 'TAddOnScope'}

class procedure TAddOnScope.Enter(const AOwnerId: string);
begin
  if GScope <> nil then
  begin
    GScope.Add(AOwnerId);
  end;
end;

class procedure TAddOnScope.Leave;
begin
  if (GScope <> nil) and (GScope.Count > 0) then
  begin
    GScope.Delete(GScope.Count - 1);
  end;
end;

class function TAddOnScope.Current: string;
begin
  Result := '';
  if (GScope <> nil) and (GScope.Count > 0) then
  begin
    Result := GScope.Last;
  end;
end;

class function TAddOnScope.Depth: Integer;
begin
  Result := 0;
  if GScope <> nil then
  begin
    Result := GScope.Count;
  end;
end;

{$ENDREGION}

{$REGION 'TContributionList'}

constructor TContributionList.Create;
begin
  inherited Create;
  FItems := TList<IContribution>.Create;
end;

destructor TContributionList.Destroy;
begin
  RevokeAll;
  FItems.Free;
  inherited;
end;

procedure TContributionList.Prune;
begin
  for var I := FItems.Count - 1 downto 0 do
  begin
    if FItems[I].Revoked then
    begin
      FItems.Delete(I);
    end;
  end;
end;

function TContributionList.Add(const AContribution: IContribution): IContribution;
begin
  Result := AContribution;
  if AContribution = nil then
  begin
    Exit;
  end;

  // 확장이 스스로 되돌린 표식이 쌓이지 않게 넣을 때 걷는다.
  Prune;
  FItems.Add(AContribution);
end;

function TContributionList.Count: Integer;
begin
  Result := 0;
  for var LItem in FItems do
  begin
    if not LItem.Revoked then
    begin
      Inc(Result);
    end;
  end;
end;

function TContributionList.CountOf(const AOwnerId: string): Integer;
begin
  Result := 0;
  for var LItem in FItems do
  begin
    if not LItem.Revoked and SameText(LItem.OwnerId, AOwnerId) then
    begin
      Inc(Result);
    end;
  end;
end;

function TContributionList.RevokeWhere(const AOwnerId: string; AAll: Boolean): Integer;
begin
  Result := 0;
  var I := FItems.Count - 1;
  while I >= 0 do
  begin
    { 주의: 되돌림이 목록을 건드릴 수 있다(다른 기여를 더 넣거나 되돌림). 그래서 표식을 먼저 꺼내고,
      번호는 매번 지금 개수로 다시 맞춘다. }
    if I >= FItems.Count then
    begin
      I := FItems.Count - 1;
      Continue;
    end;

    var LItem := FItems[I];
    if AAll or SameText(LItem.OwnerId, AOwnerId) then
    begin
      FItems.Delete(I);
      if not LItem.Revoked then
      begin
        try
          LItem.Revoke;
          Inc(Result);
        except
          on E: Exception do
          begin
            TLog.Instance.Error(SRes(@SShellApiContribText1, [E.ClassName, E.Message]), LOG_TAG);
          end;
        end;
      end;
    end;

    Dec(I);
  end;
end;

class function TContributionList.Track(const AContribution: IContribution): IContribution;
begin
  Result := AContribution;
  if Assigned(FDefault) and Assigned(AContribution) and (AContribution.OwnerId <> '') then
  begin
    FDefault.Add(AContribution);
  end;
end;

function TContributionList.RevokeOwner(const AOwnerId: string): Integer;
begin
  Result := RevokeWhere(AOwnerId, False);
end;

function TContributionList.RevokeAll: Integer;
begin
  Result := RevokeWhere('', True);
end;

{$ENDREGION}

{$REGION 'TNotifierListBase'}

constructor TNotifierListBase.Create;
begin
  inherited Create;
  if GNotifierLists <> nil then
  begin
    GNotifierLists.Add(Self);
  end;
end;

destructor TNotifierListBase.Destroy;
begin
  if GNotifierLists <> nil then
  begin
    GNotifierLists.Remove(Self);
  end;

  inherited;
end;

class function TNotifierListBase.RemoveOwnerEverywhere(const AOwnerId: string): Integer;
begin
  Result := 0;
  if (GNotifierLists = nil) or (AOwnerId = '') then
  begin
    Exit;
  end;

  // 주의: 복사본을 돈다 — 구독을 빼는 사이 구독자가 풀리며 목록 하나를 지울 수 있다.
  for var LList in GNotifierLists.ToArray do
  begin
    if GNotifierLists.IndexOf(LList) >= 0 then
    begin
      Inc(Result, LList.RemoveOwner(AOwnerId));
    end;
  end;
end;

procedure TNotifierListBase.HandleError(E: Exception);
begin
  Inc(FErrorCount);
  if Assigned(FOnError) then
  begin
    FOnError(E);
    Exit;
  end;

  TLog.Instance.Error(SRes(@SShellApiContribText2, [E.ClassName, E.Message]), LOG_TAG);
end;

{$ENDREGION}

{$REGION 'TNotifierList<T>'}

constructor TNotifierList<T>.Create;
begin
  inherited Create;
  FSlots := TList<TSlot>.Create;
end;

destructor TNotifierList<T>.Destroy;
begin
  FSlots.Free;
  inherited;
end;

function TNotifierList<T>.Add(const ANotifier: T): Integer;
var
  LSlot: TSlot;
begin
  Result := FNextIndex;
  Inc(FNextIndex);
  LSlot.Index := Result;
  LSlot.Notifier := ANotifier;
  LSlot.Alive := True;
  LSlot.Owner := TAddOnScope.Current;
  FSlots.Add(LSlot);
end;

function TNotifierList<T>.RemoveOwner(const AOwnerId: string): Integer;
begin
  Result := 0;
  if AOwnerId = '' then
  begin
    Exit;
  end;

  var LIndexes: TArray<Integer> := nil;
  for var LSlot in FSlots do
  begin
    if LSlot.Alive and SameText(LSlot.Owner, AOwnerId) then
    begin
      LIndexes := LIndexes + [LSlot.Index];
    end;
  end;

  for var LIndex in LIndexes do
  begin
    Remove(LIndex);
    Inc(Result);
  end;
end;

procedure TNotifierList<T>.Remove(AIndex: Integer);
begin
  for var I := 0 to FSlots.Count - 1 do
  begin
    if FSlots[I].Index = AIndex then
    begin
      if FDepth > 0 then
      begin
        // 알림 도중이면 자리를 지우지 않는다 — 도는 중인 번호가 밀린다. 표시만 하고 참조를 놓는다.
        var LSlot := FSlots[I];
        LSlot.Alive := False;
        LSlot.Notifier := Default(T);
        FSlots[I] := LSlot;
      end
      else
      begin
        FSlots.Delete(I);
      end;

      Exit;
    end;
  end;
end;

function TNotifierList<T>.Count: Integer;
begin
  Result := 0;
  for var LSlot in FSlots do
  begin
    if LSlot.Alive then
    begin
      Inc(Result);
    end;
  end;
end;

procedure TNotifierList<T>.Compact;
begin
  for var I := FSlots.Count - 1 downto 0 do
  begin
    if not FSlots[I].Alive then
    begin
      FSlots.Delete(I);
    end;
  end;
end;

procedure TNotifierList<T>.Notify(const AProc: TNotifyProc);
begin
  Inc(FDepth);
  try
    // 도중에 넣은 구독자는 이번 회차에 부르지 않는다 — 시작할 때의 개수까지만 돈다.
    var LCount := FSlots.Count;
    for var I := 0 to LCount - 1 do
    begin
      if not FSlots[I].Alive then
      begin
        Continue;
      end;

      // 참조를 붙들고 부른다 — 구독자가 스스로를 빼도 호출 중에 풀리지 않는다.
      var LNotifier := FSlots[I].Notifier;
      try
        AProc(LNotifier);
      except
        on E: Exception do
        begin
          HandleError(E);
        end;
      end;
    end;
  finally
    Dec(FDepth);
    if FDepth = 0 then
    begin
      Compact;
    end;
  end;
end;

procedure TNotifierList<T>.DestroyAll;
begin
  Notify(
    procedure(const ANotifier: T)
    begin
      ANotifier.Destroyed;
    end);

  if FDepth = 0 then
  begin
    FSlots.Clear;
  end
  else
  begin
    for var I := 0 to FSlots.Count - 1 do
    begin
      Remove(FSlots[I].Index);
    end;
  end;
end;

{$ENDREGION}

var
  ApiContribResStrings: array[0..1] of TResStringItem;

initialization
  ApiContribResStrings[0].Res := @SShellApiContribText1; ApiContribResStrings[0].Name := 'SShellApiContribText1';
  ApiContribResStrings[1].Res := @SShellApiContribText2; ApiContribResStrings[1].Name := 'SShellApiContribText2';
  RegisterLangStrings('AppShell.Api.Contrib', ApiContribResStrings);
  GScope := TList<string>.Create;
  GNotifierLists := TList<TNotifierListBase>.Create;

finalization
  UnregisterLangStrings(ApiContribResStrings);
  FreeAndNil(GNotifierLists);
  FreeAndNil(GScope);

end.
