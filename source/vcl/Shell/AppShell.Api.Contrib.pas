/// <summary>
///   Contribution tokens and notification lists: the common framework for undoing what an add-on put into the shell,
///   and for the shell to notify subscribers.
/// </summary>
/// <remarks>
///   <para>The shell services' <c>Add…</c> all return <c>IContribution</c>. The ID of the current add-on
///   (<c>TAddOnScope.Current</c>) is attached to the token, and when an add-on is unloaded the shell removes only that
///   add-on's ones, in reverse order of insertion, with <c>TContributionList.RevokeOwner</c>.</para>
///   <para>Notifications have the shape of the IDE ToolsAPI: <c>AddNotifier(N): Integer</c> /
///   <c>RemoveNotifier(Index)</c>. Even if one subscriber raises an exception, the others are notified. A
///   subscription also carries the add-on ID of that time, and when an add-on is unloaded the shell removes its
///   subscriptions from all lists with <c>TNotifierListBase.RemoveOwnerEverywhere</c>.</para>
///   <para>Warning: main thread only: there is no locking.</para>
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
  ///   Token of one thing put into the shell (command, menu item, panel, status panel, runner …). Undone with
  ///   <c>Revoke</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: releasing the token (reference 0) does not undo it. A contribution lives until <c>Revoke</c> is called
  ///   or the shell unloads the add-on, so that a registration does not disappear even if the result is discarded in
  ///   <c>initialization</c>.
  /// </remarks>
  IContribution = interface
    ['{5891C8E9-6F4B-439F-8C18-3194DCC61E79}']
    /// <summary>Undoes it. From the second call on, does nothing.</summary>
    procedure Revoke;
    /// <summary>ID of the add-on that put it in. An empty string if the shell or app put it in.</summary>
    function  OwnerId: string;
    /// <summary>Whether it has already been undone.</summary>
    function  Revoked: Boolean;
  end;

  /// <summary>
  ///   Default contribution token: holds the procedure to call when undoing. Service implementations create and return
  ///   it.
  /// </summary>
  TContribution = class(TInterfacedObject, IContribution)
  strict private
    FOwnerId: string;
    FRevoke: TProc;
    FRevoked: Boolean;
  public
    /// <summary>Creates with the current add-on (<c>TAddOnScope.Current</c>) as owner.</summary>
    /// <param name="ARevoke">What to call once when undoing. If nil, only the mark changes.</param>
    constructor Create(const ARevoke: TProc); overload;
    /// <summary>Creates with an explicit owner.</summary>
    /// <param name="AOwnerId">Owner add-on ID. An empty string means shell or app.</param>
    /// <param name="ARevoke">What to call once when undoing.</param>
    constructor Create(const AOwnerId: string; const ARevoke: TProc); overload;

    /// <summary>
    ///   Undoes it. The undo procedure is released first and then called, so even if it calls <c>Revoke</c> again it
    ///   runs only once.
    /// </summary>
    procedure Revoke;
    /// <summary>Owner add-on ID.</summary>
    function  OwnerId: string;
    /// <summary>Whether it has already been undone.</summary>
    function  Revoked: Boolean;
  end;

  /// <summary>
  ///   The add-on currently putting something into the shell: stacked while the shell calls the add-on's
  ///   <c>Initialize</c>.
  /// </summary>
  /// <remarks>
  ///   Warning: call <c>Enter</c> and <c>Leave</c> as a pair inside <c>try..finally</c>. If the pair is off, later
  ///   contributions attach to the wrong add-on, and unloading that add-on removes someone else's too.
  /// </remarks>
  TAddOnScope = record
  public
    /// <summary>Enters an add-on context (can be nested).</summary>
    class procedure Enter(const AOwnerId: string); static;
    /// <summary>Leaves the innermost context. Does nothing outside a context.</summary>
    class procedure Leave; static;
    /// <summary>ID of the innermost add-on. An empty string outside a context (shell or app).</summary>
    class function  Current: string; static;
    /// <summary>Nesting depth.</summary>
    class function  Depth: Integer; static;
  end;

  /// <summary>
  ///   List of contribution tokens the shell received. Undoes them per add-on in reverse order of insertion.
  /// </summary>
  TContributionList = class
  strict private
    FItems: TList<IContribution>;
    // Warning: keep it after the instance fields: fields written after a class var in the same section all become class variables.
    class var FDefault: TContributionList;
    procedure Prune;
    function  RevokeWhere(const AOwnerId: string; AAll: Boolean): Integer;
  public
    constructor Create;
    /// <summary>Undoes and frees all remaining contributions.</summary>
    destructor Destroy; override;

    /// <summary>Inserts a token and returns it as is (services use it as <c>Result := List.Add(…)</c>).</summary>
    function  Add(const AContribution: IContribution): IContribution;
    /// <summary>Number of tokens not yet undone.</summary>
    function  Count: Integer;
    /// <summary>Number of tokens of that add-on not yet undone (case-insensitive).</summary>
    function  CountOf(const AOwnerId: string): Integer;
    /// <summary>
    ///   Undoes that add-on's tokens in reverse order of insertion and removes them from the list. Even if one undo
    ///   raises an exception, the rest go on.
    /// </summary>
    /// <returns>Number undone.</returns>
    function  RevokeOwner(const AOwnerId: string): Integer;
    /// <summary>Undoes all tokens in reverse order of insertion.</summary>
    function  RevokeAll: Integer;
    /// <summary>
    ///   Puts a token an add-on inserted into the shell's list (<see cref="Default"/>) and returns it as is: services
    ///   outside the shell body (the run, permission and web screen services the business shell plugs in) use it as
    ///   <c>Result := TContributionList.Track(…)</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: if not put in, that token is not removed even when the add-on is unloaded: the service stays holding
    ///   the add-on's code (runner, sink, op handler), and when the service is released later it calls code of the
    ///   unloaded BPL and raises an AV.
    ///   Warning: tokens put in by the app or shell (no owner) are not added: when the shell removes the list, the
    ///   service may already be released. The one who put them in undoes them.
    /// </remarks>
    class function Track(const AContribution: IContribution): IContribution; static;
    /// <summary>The shell's contribution list: set by the shell context when it is created and cleared when released. nil
/// if there is no shell.</summary>
    class property Default: TContributionList read FDefault write FDefault;
  end;

  /// <summary>
  ///   Root of notification receivers. All shell notification interfaces (<c>ISC…Notifier</c>) inherit from it.
  /// </summary>
  INotifier = interface
    ['{946E9438-4BFE-471E-98B0-76F755D9CB09}']
    /// <summary>
    ///   The service that was sending notifications is going away. The receiver releases the service reference and
    ///   subscription number it holds (there is no need to call <c>RemoveNotifier</c> after this).
    /// </summary>
    procedure Destroyed;
  end;

  /// <summary>Handler that receives subscriber exceptions.</summary>
  TNotifierErrorProc = reference to procedure(E: Exception);

  /// <summary>
  ///   Non-generic base of notification lists: places exception handling where it is compiled only once.
  /// </summary>
  TNotifierListBase = class
  strict private
    FErrorCount: Integer;
    FOnError: TNotifierErrorProc;
  protected
    /// <summary>Handles the exception of one subscriber: passed to <c>OnError</c> if set, otherwise logged.</summary>
    procedure HandleError(E: Exception);
  public
    /// <summary>Creates the list and puts it on the process's table of lists.</summary>
    constructor Create;
    /// <summary>Removes it from the table of lists.</summary>
    destructor Destroy; override;
    /// <summary>Removes all subscriptions that add-on put in (does not call <c>Destroyed</c>).</summary>
    /// <param name="AOwnerId">Add-on ID. If an empty string, nothing is removed (shell and app
    /// subscriptions).</param>
    /// <returns>Number removed.</returns>
    function  RemoveOwner(const AOwnerId: string): Integer; virtual; abstract;
    /// <summary>
    ///   Removes that add-on's subscriptions from all live notification lists: called by the add-on manager when
    ///   unloading an add-on.
    /// </summary>
    /// <returns>Number removed.</returns>
    class function RemoveOwnerEverywhere(const AOwnerId: string): Integer; static;
    /// <summary>Number of exceptions subscribers have raised so far (for diagnosis and tests).</summary>
    property ErrorCount: Integer read FErrorCount;
    /// <summary>Subscriber exception handler. If empty, logged as an error in <c>Log</c>.</summary>
    property OnError: TNotifierErrorProc read FOnError write FOnError;
  end;

  /// <summary>
  ///   Notification list in the ToolsAPI shape: add and remove by number, and adding or removing during a notification
  ///   is safe.
  /// </summary>
  /// <remarks>
  ///   <para>Numbers are not reused. Calling <c>Remove</c> again with a removed number does not remove someone else's
  ///   subscription.</para>
  ///   <para>Warning: a subscriber removed during a notification receives nothing more, <b>even in that round</b>. A
  ///   subscriber added during a notification receives from the next round.</para>
  /// </remarks>
  TNotifierList<T: INotifier> = class(TNotifierListBase)
  public type
    /// <summary>What to do for one subscriber.</summary>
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

    /// <summary>Adds a subscriber and returns its number (from 0, not reused). The current add-on
/// (<c>TAddOnScope.Current</c>) becomes the owner.</summary>
    function  Add(const ANotifier: T): Integer;
    /// <summary>Removes the subscriber of that number. Does nothing for a number that does not exist.</summary>
    procedure Remove(AIndex: Integer);
    /// <summary>Number of live subscribers.</summary>
    function  Count: Integer;
    /// <summary>
    ///   Calls <c>AProc</c> for each live subscriber. The exception of one subscriber is sent to <c>HandleError</c> and
    ///   the loop continues.
    /// </summary>
    procedure Notify(const AProc: TNotifyProc);
    /// <summary>Notifies all subscribers with <c>Destroyed</c> and empties the list (when the service goes
/// away).</summary>
    procedure DestroyAll;
    /// <summary>Removes all subscriptions that add-on put in.</summary>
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
