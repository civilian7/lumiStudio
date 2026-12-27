/// <summary>
///   전역 핫키 컴포넌트. 앱이 뒤에 있어도 정해 둔 키를 누르면 할 일을 실행합니다.
/// </summary>
/// <remarks>
///   <para>폼에 놓고 <c>Items</c> 에 항목을 더하거나, 코드에서 바로 씁니다:</para>
///   <code>
///   if not GlobalHotKeys1.Add('show', 'Ctrl+Alt+S', procedure begin Show; end) then
///     ShowMessage(GlobalHotKeys1.Find('show').ErrorText);
///
///   TGlobalHotKeys.Instance.Add('show', MOD_ALT, VK_F2, procedure begin Show; end);
///   </code>
///
///   <para><b>모달 창이 떠 있어도 실행한다.</b> 앱의 어느 창이 앞에 있는지와 상관없이 받는 것이 전역 핫키다.
///   막아야 하면 컴포넌트의 <c>OnExecute</c> 에서 <c>AHandled := True</c> 로 둔다. 다만 한 항목이 할 일을 하는 동안
///   (그 안에서 연 대화상자가 떠 있는 동안) 다시 누른 <b>같은</b> 항목은 버린다 — 대화상자가 겹겹이 쌓이지 않는다.</para>
///   <para><b>디자인 때는 등록하지 않는다.</b> 디자이너가 도는 동안 IDE 가 그 키를 차지하지 않는다.</para>
///   <para>주의: 등록과 실행은 처음 등록한 스레드에서 한다. 메인 스레드에서만 쓸 것.</para>
/// </remarks>
unit Vcl.GlobalHotKeys;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Async,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.ItemAction,
  Vcl.KeyCaptureEdit;
{$ENDREGION}

const
  { Add 의 수정자. Windows 의 MOD_* 와 값이 같다. }
  MOD_NONE  = 0;
  MOD_ALT   = 1;
  MOD_CTRL  = 2;
  MOD_SHIFT = 4;
  MOD_WIN   = 8;

type
  TGlobalHotKeys = class;
  TGlobalHotKeyItem = class;

  /// <summary>항목의 등록 상태.</summary>
  TGlobalHotKeyStatus = (
    /// <summary>등록하지 않았다 — 꺼져 있거나, 키가 없거나, 디자인 때다.</summary>
    ghNone,
    /// <summary>등록됐다.</summary>
    ghRegistered,
    /// <summary>다른 프로그램이나 이 프로그램의 다른 항목이 이미 쓰는 키다.</summary>
    ghInUse,
    /// <summary>그 밖의 까닭으로 등록하지 못했다. <see cref="TGlobalHotKeyItem.ErrorText"/> 참조.</summary>
    ghFailed
  );

  /// <summary>항목 하나를 알리는 이벤트.</summary>
  TGlobalHotKeyEvent = procedure(ASender: TObject; AItem: TGlobalHotKeyItem) of object;

  /// <summary>핫키가 눌렸을 때의 공통 이벤트.</summary>
  /// <param name="AHandled"><c>True</c> 로 바꾸면 항목이 할 일은 실행하지 않는다.</param>
  TGlobalHotKeyExecuteEvent = procedure(ASender: TObject; AItem: TGlobalHotKeyItem; var AHandled: Boolean) of object;

  /// <summary>전역 핫키 하나.</summary>
  /// <remarks>
  ///   할 일은 하나만 실행한다 — 코드의 <c>Add</c> 로 준 프로시저, 없으면 <c>OnExecute</c>, 그것도 없으면
  ///   <c>Action</c>. 연결한 액션이 꺼져 있으면(<c>Enabled = False</c>) 어느 것도 실행하지 않는다. 그동안에도 키는
  ///   등록된 채다. 키를 다른 프로그램에 내주려면 항목의 <c>Enabled</c> 를 끈다.
  /// </remarks>
  TGlobalHotKeyItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    { 마지막으로 등록해 본 조합(Wanted 의 값). 0 이면 해 본 적이 없다. }
    FApplied: Cardinal;
    FEnabled: Boolean;
    FErrorCode: Cardinal;
    FHandler: TProc;
    FHotKeyId: Integer;
    FName: string;
    FRepeats: Boolean;
    FRunning: Boolean;
    FShortCut: TShortCut;
    FStatus: TGlobalHotKeyStatus;
    { KeyText 로 받았으나 풀지 못한 글 }
    FUnknownText: string;
    { 등록을 받은 창. 0 이면 등록돼 있지 않다. }
    FWindow: HWND;
    FWinKey: Boolean;

    FOnExecute: TNotifyEvent;
    function  GetAction: TBasicAction;
    function  GetErrorText: string;
    function  GetHotKeys: TGlobalHotKeys;
    function  GetKeyText: string;
    function  GetRegistered: Boolean;
    function  KeyStatus: TKeyStatus;
    function  Matches(ALParam: LPARAM): Boolean;
    procedure Release;
    procedure SetAction(AValue: TBasicAction);
    procedure SetEnabled(AValue: Boolean);
    procedure SetKeys(AShortCut: TShortCut; AWinKey: Boolean; const AUnknownText: string);
    procedure SetKeyText(const AValue: string);
    procedure SetName(const AValue: string);
    procedure SetRepeats(AValue: Boolean);
    procedure SetShortCut(AValue: TShortCut);
    procedure SetWinKey(AValue: Boolean);
    { 등록해 본다. 이 조합으로 처음 실패했으면 True. }
    function  TryRegister(AHotKeys: TGlobalHotKeys): Boolean;
    { 지금 등록돼 있어야 할 조합: 아래 16비트는 키, 위 16비트는 MOD_*. 등록할 것이 없으면 0. }
    function  Wanted: Cardinal;
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;

    /// <summary>입력 칸이 받은 단축키를 이 항목의 키로 쓰고, 등록된 결과를 입력 칸의 <c>Status</c> 에 돌려준다.</summary>
    /// <returns>등록하지 못했으면 <c>False</c>. 컴포넌트나 항목이 꺼져 있어 등록하지 않았으면 <c>True</c> 이고 배지는 없다.</returns>
    function  ApplyFrom(AEdit: TKeyCaptureEdit): Boolean;
    /// <summary>눌렸을 때와 똑같이 할 일을 실행한다.</summary>
    procedure Execute;
    /// <summary>이 항목의 키와 등록 상태를 입력 칸에 보인다.</summary>
    procedure ShowIn(AEdit: TKeyCaptureEdit);

    /// <summary>등록에 실패한 Windows 오류 번호. 실패하지 않았으면 0.</summary>
    property ErrorCode: Cardinal read FErrorCode;
    /// <summary>등록하지 못한 까닭. 실패하지 않았으면 빈 문자열.</summary>
    property ErrorText: string read GetErrorText;
    /// <summary>코드에서 주는 할 일. 있으면 <c>OnExecute</c> 와 <c>Action</c> 대신 실행한다.</summary>
    property Handler: TProc read FHandler write FHandler;
    /// <summary><c>WM_HOTKEY</c> 의 <c>wParam</c> 으로 오는 번호. 등록한 적이 없으면 0.</summary>
    property HotKeyId: Integer read FHotKeyId;
    /// <summary>
    ///   Win 키까지 담은 단축키 글(<c>'Win+Ctrl+Shift+K'</c>). <c>TKeyCaptureEdit.Shortcut</c> 의 글을 그대로 받는다.
    /// </summary>
    /// <remarks>풀지 못하는 글을 넣으면 예외 없이 <c>ghFailed</c> 가 된다.</remarks>
    property KeyText: string read GetKeyText write SetKeyText;
    /// <summary>지금 등록돼 있는지.</summary>
    property Registered: Boolean read GetRegistered;
    /// <summary>등록 상태.</summary>
    property Status: TGlobalHotKeyStatus read FStatus;
  published
    /// <summary>눌렀을 때 실행할 액션.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>끄면 등록을 푼다.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>항목을 찾는 이름. 대소문자를 가리지 않는다.</summary>
    property Name: string read FName write SetName;
    /// <summary>누르고 있는 동안 되풀이할지. 끄면 한 번 누를 때 한 번만 실행한다(<c>MOD_NOREPEAT</c>).</summary>
    property Repeats: Boolean read FRepeats write SetRepeats default False;
    /// <summary>단축키. Win 키는 여기에 담기지 않는다 — <see cref="WinKey"/>.</summary>
    /// <remarks>
    ///   주의: 수정자 없이 글자 키를 등록하면 <b>모든 프로그램에서 그 글자를 칠 수 없다</b>.
    /// </remarks>
    property ShortCut: TShortCut read FShortCut write SetShortCut default 0;
    /// <summary>Win 키를 함께 누르는 조합인지.</summary>
    /// <remarks>주의: <c>Win+L</c> 처럼 Windows 가 쓰는 조합은 등록되지 않는다.</remarks>
    property WinKey: Boolean read FWinKey write SetWinKey default False;

    /// <summary>눌렀을 때. 보낸 쪽은 이 항목이다.</summary>
    property OnExecute: TNotifyEvent read FOnExecute write FOnExecute;
  end;

  /// <summary>전역 핫키 목록.</summary>
  /// <remarks>여러 항목의 키를 한꺼번에 바꿀 때는 <c>BeginUpdate</c>·<c>EndUpdate</c> 로 묶는다. 서로 맞바꿔도 겹치지 않는다.</remarks>
  TGlobalHotKeyItems = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGlobalHotKeyItem;
    procedure SetItem(AIndex: Integer; AValue: TGlobalHotKeyItem);
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>빈 항목을 끝에 더한다.</summary>
    function  Add: TGlobalHotKeyItem;
    /// <summary>이름으로 찾는다. 없거나 이름이 비었으면 <c>nil</c>.</summary>
    function  Find(const AName: string): TGlobalHotKeyItem;
    property Items[AIndex: Integer]: TGlobalHotKeyItem read GetItem write SetItem; default;
  end;

  /// <summary>전역 핫키를 등록하고, 눌리면 할 일을 실행하는 컴포넌트.</summary>
  /// <remarks>
  ///   실행 중인 처리기가 항목을 지우거나 이 컴포넌트를 없애도 된다. 처리기의 예외는
  ///   <c>Application.HandleException</c> 으로 간다.
  /// </remarks>
  TGlobalHotKeys = class(TComponent)
  private
    FActive: Boolean;
    { 처리기가 이 컴포넌트를 없앴는지 돌아와서 확인한다 }
    FAlive: IAliveToken;
    FHandle: HWND;
    FItems: TGlobalHotKeyItems;
    FLastHotKeyId: Integer;

    FOnExecute: TGlobalHotKeyExecuteEvent;
    FOnRegisterFailed: TGlobalHotKeyEvent;
    class function GetInstance: TGlobalHotKeys; static;
    procedure ExecuteItem(AItem: TGlobalHotKeyItem);
    function  GetCount: Integer;
    function  GetHandle: HWND;
    function  ItemByHotKeyId(AHotKeyId: Integer): TGlobalHotKeyItem;
    function  NewHotKeyId: Integer;
    function  Put(const AName: string; AShortCut: TShortCut; AWinKey: Boolean; const AUnknownText: string;
      const AHandler: TProc): Boolean;
    procedure RunItem(AItem: TGlobalHotKeyItem);
    procedure SetActive(AValue: Boolean);
    procedure SetItems(AValue: TGlobalHotKeyItems);
    { 항목들이 바란 대로 등록을 맞춘다: 달라진 것을 모두 푼 뒤에 등록한다 }
    procedure Sync;
    procedure WndProc(var AMessage: TMessage);
  protected
    procedure Loaded; override;
    /// <summary>항목이 등록되지 못했을 때.</summary>
    procedure DoRegisterFailed(AItem: TGlobalHotKeyItem); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>핫키를 더하고 등록한다. 같은 이름이 있으면 그 항목의 키와 할 일을 바꾼다(옛 등록은 푼다).</summary>
    /// <param name="AName">이름. 대소문자를 가리지 않는다.</param>
    /// <param name="AShortCut">단축키(<c>TextToShortCut</c>, <c>Vcl.ShortCuts.ShortCut</c>).</param>
    /// <param name="AHandler">눌렀을 때 할 일.</param>
    /// <returns>
    ///   등록하지 못했으면 <c>False</c>. 항목은 남아 있고 까닭은 <c>Find(AName).ErrorText</c> 에 있다.
    ///   <c>Active</c> 가 꺼져 있으면 <c>True</c> 이고, 켤 때 등록한다.
    /// </returns>
    function  Add(const AName: string; AShortCut: TShortCut; const AHandler: TProc): Boolean; overload;
    /// <summary>단축키를 글로 준다(<c>'Win+Shift+K'</c>, <c>TKeyCaptureEdit.Shortcut</c>).</summary>
    function  Add(const AName, AKeyText: string; const AHandler: TProc): Boolean; overload;
    /// <summary>단축키를 Windows 의 값으로 준다(<c>MOD_ALT or MOD_CTRL</c>, <c>VK_F2</c>).</summary>
    function  Add(const AName: string; AModifiers, AKey: Cardinal; const AHandler: TProc): Boolean; overload;
    /// <summary>모든 항목을 지우고 등록을 푼다.</summary>
    procedure Clear;
    /// <summary>이름으로 찾는다. 없으면 <c>nil</c>.</summary>
    function  Find(const AName: string): TGlobalHotKeyItem;
    /// <summary>항목을 지우고 등록을 푼다.</summary>
    /// <returns>그런 이름이 없으면 <c>False</c>.</returns>
    function  Remove(const AName: string): Boolean;
    /// <summary>등록하지 못한 항목을 다시 등록해 본다. 키를 쓰던 프로그램이 끝난 뒤에 부른다.</summary>
    /// <returns>등록하지 못한 항목이 남지 않았으면 <c>True</c>.</returns>
    function  Retry: Boolean;

    /// <summary>항목 수.</summary>
    property Count: Integer read GetCount;
    /// <summary><c>WM_HOTKEY</c> 를 받는 숨은 창. 처음 물을 때 만들어진다.</summary>
    property Handle: HWND read GetHandle;
    /// <summary>앱이 함께 쓰는 하나. 처음 쓸 때 만들어지고 프로그램이 끝날 때 없어진다.</summary>
    class property Instance: TGlobalHotKeys read GetInstance;
  published
    /// <summary>끄면 모든 항목의 등록을 풀고, 켜면 다시 등록한다.</summary>
    property Active: Boolean read FActive write SetActive default True;
    /// <summary>핫키 목록.</summary>
    property Items: TGlobalHotKeyItems read FItems write SetItems;

    /// <summary>어느 항목이든 눌렸을 때, 그 항목이 할 일을 하기 전에.</summary>
    property OnExecute: TGlobalHotKeyExecuteEvent read FOnExecute write FOnExecute;
    /// <summary>항목을 등록하지 못했을 때. 같은 키로 다시 해 본 실패는 알리지 않는다.</summary>
    property OnRegisterFailed: TGlobalHotKeyEvent read FOnRegisterFailed write FOnRegisterFailed;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Base.Forms,
  Vcl.ShortCuts;
{$ENDREGION}

resourcestring
  SGlobalHotKeyInUse = '다른 곳에서 이미 쓰는 키입니다.';
  SGlobalHotKeyUnknownKey = '알 수 없는 키입니다: %s';

const
  { Wanted 의 값: KeyText 로 풀 수 없는 글을 받았다 }
  UNKNOWN_KEY = High(Cardinal);
  { 앱이 쓸 수 있는 핫키 번호의 끝. 그 위는 DLL 몫이다. }
  LAST_HOTKEY_ID = $BFFF;
  WIN_PREFIX = 'Win+';

var
  GInstance: TGlobalHotKeys;

{ 글을 단축키와 Win 키로 푼다. 모르는 키면 단축키가 0 이다. }
procedure ParseKeyText(const AText: string; out AShortCut: TShortCut; out AWinKey: Boolean);
begin
  var LRest := AText.Trim;
  var LPlace := 0;
  if SameText(Copy(LRest, 1, Length(WIN_PREFIX)), WIN_PREFIX) then
  begin
    LPlace := 1;
  end
  else
  begin
    { 'Ctrl+Win+K' 처럼 다른 수정자 뒤에 온 것 }
    var LInside := Pos('+' + LowerCase(WIN_PREFIX), LowerCase(LRest));
    if LInside > 0 then
      LPlace := LInside + 1;
  end;

  AWinKey := LPlace > 0;
  if AWinKey then
    Delete(LRest, LPlace, Length(WIN_PREFIX));

  AShortCut := KeyTextToShortCut(LRest);
end;

{$REGION 'TGlobalHotKeyItem'}
constructor TGlobalHotKeyItem.Create(ACollection: TCollection);
begin
  inherited;

  FEnabled := True;
end;

destructor TGlobalHotKeyItem.Destroy;
begin
  FreeAndNil(FActionLink);

  { 등록은 목록에서 빠질 때 푼다(TGlobalHotKeyItems.Notify) }
  inherited;
end;

procedure TGlobalHotKeyItem.Assign(ASource: TPersistent);
begin
  if not (ASource is TGlobalHotKeyItem) then
  begin
    inherited;
    Exit;
  end;

  var LSource := TGlobalHotKeyItem(ASource);
  FName := LSource.FName;
  FShortCut := LSource.FShortCut;
  FWinKey := LSource.FWinKey;
  FUnknownText := LSource.FUnknownText;
  FRepeats := LSource.FRepeats;
  FEnabled := LSource.FEnabled;
  FHandler := LSource.FHandler;
  FOnExecute := LSource.FOnExecute;
  Action := LSource.Action;

  Changed(False);
end;

function TGlobalHotKeyItem.GetHotKeys: TGlobalHotKeys;
begin
  Result := nil;
  if Assigned(Collection) and (Collection.Owner is TGlobalHotKeys) then
  begin
    Result := TGlobalHotKeys(Collection.Owner);
  end;
end;

function TGlobalHotKeyItem.GetDisplayName: string;
begin
  Result := FName;
  if Result = '' then
    Result := KeyText;

  if Result = '' then
    Result := inherited GetDisplayName;
end;

function TGlobalHotKeyItem.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TGlobalHotKeyItem.SetAction(AValue: TBasicAction);
begin
  { 액션의 값은 눌렸을 때 링크에서 읽는다 — 옮겨 둘 것이 없다 }
  SetItemAction(FActionLink, Self, AValue, nil);
end;

function TGlobalHotKeyItem.GetErrorText: string;
begin
  if FStatus in [ghNone, ghRegistered] then
    Result := ''
  else if FStatus = ghInUse then
    Result := SRes(@SGlobalHotKeyInUse)
  else if FUnknownText <> '' then
    Result := Format(SRes(@SGlobalHotKeyUnknownKey), [FUnknownText])
  else
    Result := SysErrorMessage(FErrorCode);
end;

function TGlobalHotKeyItem.GetRegistered: Boolean;
begin
  Result := FStatus = ghRegistered;
end;

function TGlobalHotKeyItem.GetKeyText: string;
begin
  if FUnknownText <> '' then
    Exit(FUnknownText);

  Result := ShortCutToKeyText(FShortCut);
  if FWinKey and (Result <> '') then
    Result := WIN_PREFIX + Result;
end;

procedure TGlobalHotKeyItem.SetKeyText(const AValue: string);
begin
  var LShortCut: TShortCut;
  var LWinKey: Boolean;
  ParseKeyText(AValue, LShortCut, LWinKey);

  if LShortCut <> 0 then
    SetKeys(LShortCut, LWinKey, '')
  else
    SetKeys(0, False, AValue.Trim);
end;

procedure TGlobalHotKeyItem.SetKeys(AShortCut: TShortCut; AWinKey: Boolean; const AUnknownText: string);
begin
  if (FShortCut = AShortCut) and (FWinKey = AWinKey) and (FUnknownText = AUnknownText) then
    Exit;

  FShortCut := AShortCut;
  FWinKey := AWinKey;
  FUnknownText := AUnknownText;
  Changed(False);
end;

procedure TGlobalHotKeyItem.SetShortCut(AValue: TShortCut);
begin
  SetKeys(AValue, FWinKey, '');
end;

procedure TGlobalHotKeyItem.SetWinKey(AValue: Boolean);
begin
  SetKeys(FShortCut, AValue, FUnknownText);
end;

procedure TGlobalHotKeyItem.SetName(const AValue: string);
begin
  if FName <> AValue then
  begin
    FName := AValue;
    Changed(False);
  end;
end;

procedure TGlobalHotKeyItem.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Changed(False);
  end;
end;

procedure TGlobalHotKeyItem.SetRepeats(AValue: Boolean);
begin
  if FRepeats <> AValue then
  begin
    FRepeats := AValue;
    Changed(False);
  end;
end;

function TGlobalHotKeyItem.Wanted: Cardinal;
begin
  Result := 0;

  var LHotKeys := GetHotKeys;
  if (LHotKeys = nil) or not LHotKeys.FActive or not FEnabled or (csDesigning in LHotKeys.ComponentState) then
    Exit;

  if FUnknownText <> '' then
    Exit(UNKNOWN_KEY);

  var LKey: Cardinal := FShortCut and $FF;
  if LKey = 0 then
    Exit;

  var LModifiers: Cardinal := 0;
  if FShortCut and scAlt <> 0 then
    LModifiers := LModifiers or MOD_ALT;
  if FShortCut and scCtrl <> 0 then
    LModifiers := LModifiers or MOD_CTRL;
  if FShortCut and scShift <> 0 then
    LModifiers := LModifiers or MOD_SHIFT;
  if FWinKey then
    LModifiers := LModifiers or MOD_WIN;
  if not FRepeats then
    LModifiers := LModifiers or MOD_NOREPEAT;

  Result := (LModifiers shl 16) or LKey;
end;

procedure TGlobalHotKeyItem.Release;
begin
  if FWindow <> 0 then
  begin
    UnregisterHotKey(FWindow, FHotKeyId);
    FWindow := 0;
  end;

  FApplied := 0;
  FErrorCode := 0;
  FStatus := ghNone;
end;

function TGlobalHotKeyItem.TryRegister(AHotKeys: TGlobalHotKeys): Boolean;
begin
  Result := False;

  var LWanted := Wanted;
  if (LWanted = 0) or (FStatus = ghRegistered) then
    Exit;

  var LFirst := FApplied <> LWanted;
  FApplied := LWanted;

  if LWanted = UNKNOWN_KEY then
  begin
    FErrorCode := ERROR_INVALID_PARAMETER;
    FStatus := ghFailed;
    Exit(LFirst);
  end;

  if FHotKeyId = 0 then
    FHotKeyId := AHotKeys.NewHotKeyId;

  var LWindow := AHotKeys.Handle;
  if RegisterHotKey(LWindow, FHotKeyId, LWanted shr 16, LWanted and $FFFF) then
  begin
    FWindow := LWindow;
    FErrorCode := 0;
    FStatus := ghRegistered;
    Exit;
  end;

  FErrorCode := GetLastError;
  FStatus := if FErrorCode = ERROR_HOTKEY_ALREADY_REGISTERED then ghInUse else ghFailed;
  Result := LFirst;
end;

{ 키를 바꾸거나 등록을 푼 뒤에도 앞서 큐에 들어간 메시지가 온다 — 지금 등록한 조합인지 본다 }
function TGlobalHotKeyItem.Matches(ALParam: LPARAM): Boolean;
begin
  var LModifiers := Cardinal(ALParam and $FFFF);
  var LKey := Cardinal((ALParam shr 16) and $FFFF);
  Result := (FStatus = ghRegistered) and (LKey = FApplied and $FFFF) and
    (LModifiers = (FApplied shr 16) and not Cardinal(MOD_NOREPEAT));
end;

function TGlobalHotKeyItem.KeyStatus: TKeyStatus;
begin
  case FStatus of
    ghNone:       Result := ksNone;
    ghRegistered: Result := ksRegistered;
  else
    Result := ksUnregistered;
  end;
end;

procedure TGlobalHotKeyItem.ShowIn(AEdit: TKeyCaptureEdit);
begin
  AEdit.Shortcut := KeyText;
  AEdit.Status := KeyStatus;
end;

function TGlobalHotKeyItem.ApplyFrom(AEdit: TKeyCaptureEdit): Boolean;
begin
  var LHotKeys := GetHotKeys;
  if LHotKeys = nil then
  begin
    KeyText := AEdit.Shortcut;
    AEdit.Status := ksNone;
    Exit(True);
  end;

  { 등록하지 못한 것을 알리는 처리기가 항목이나 컴포넌트를 없앨 수 있다 }
  var LAlive := LHotKeys.FAlive;
  var LItemID := ID;
  KeyText := AEdit.Shortcut;
  if not LAlive.Alive or (LHotKeys.FItems.FindItemID(LItemID) <> Self) then
    Exit(False);

  AEdit.Status := KeyStatus;
  Result := AEdit.Status <> ksUnregistered;
end;

procedure TGlobalHotKeyItem.Execute;
begin
  var LHotKeys := GetHotKeys;
  if Assigned(LHotKeys) then
    LHotKeys.ExecuteItem(Self);
end;
{$ENDREGION}

{$REGION 'TGlobalHotKeyItems'}
constructor TGlobalHotKeyItems.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TGlobalHotKeyItem);
end;

function TGlobalHotKeyItems.Add: TGlobalHotKeyItem;
begin
  Result := TGlobalHotKeyItem(inherited Add);
end;

function TGlobalHotKeyItems.Find(const AName: string): TGlobalHotKeyItem;
begin
  if AName <> '' then
  begin
    for var I := 0 to Count - 1 do
    begin
      if SameText(Items[I].Name, AName) then
        Exit(Items[I]);
    end;
  end;

  Result := nil;
end;

function TGlobalHotKeyItems.GetItem(AIndex: Integer): TGlobalHotKeyItem;
begin
  Result := TGlobalHotKeyItem(inherited Items[AIndex]);
end;

procedure TGlobalHotKeyItems.SetItem(AIndex: Integer; AValue: TGlobalHotKeyItem);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TGlobalHotKeyItems.Notify(AItem: TCollectionItem; AAction: TCollectionNotification);
begin
  if AAction in [cnExtracting, cnDeleting] then
    TGlobalHotKeyItem(AItem).Release;

  inherited;
end;

procedure TGlobalHotKeyItems.Update(AItem: TCollectionItem);
begin
  inherited;

  { 마지막 일이어야 한다: 등록 실패를 받은 처리기가 이 목록을 없앨 수 있다 }
  if Owner is TGlobalHotKeys then
    TGlobalHotKeys(Owner).Sync;
end;
{$ENDREGION}

{$REGION 'TGlobalHotKeys'}
constructor TGlobalHotKeys.Create(AOwner: TComponent);
begin
  inherited;

  FAlive := TAsync.NewAliveToken;
  FActive := True;
  FItems := TGlobalHotKeyItems.Create(Self);
end;

destructor TGlobalHotKeys.Destroy;
begin
  if GInstance = Self then
    GInstance := nil;

  if Assigned(FAlive) then
    FAlive.Alive := False;

  { 항목이 등록을 풀고 나서 창을 없앤다 }
  FreeAndNil(FItems);
  if FHandle <> 0 then
  begin
    DeallocateHWnd(FHandle);
    FHandle := 0;
  end;

  inherited;
end;

class function TGlobalHotKeys.GetInstance: TGlobalHotKeys;
begin
  if GInstance = nil then
    GInstance := TGlobalHotKeys.Create(nil);

  Result := GInstance;
end;

procedure TGlobalHotKeys.Loaded;
begin
  inherited;

  Sync;
end;

function TGlobalHotKeys.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TGlobalHotKeys.GetHandle: HWND;
begin
  if FHandle = 0 then
    FHandle := AllocateHWnd(WndProc);

  Result := FHandle;
end;

procedure TGlobalHotKeys.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    Sync;
  end;
end;

procedure TGlobalHotKeys.SetItems(AValue: TGlobalHotKeyItems);
begin
  FItems.Assign(AValue);
end;

function TGlobalHotKeys.NewHotKeyId: Integer;
begin
  repeat
    FLastHotKeyId := if FLastHotKeyId >= LAST_HOTKEY_ID then 1 else FLastHotKeyId + 1;
  until ItemByHotKeyId(FLastHotKeyId) = nil;

  Result := FLastHotKeyId;
end;

function TGlobalHotKeys.ItemByHotKeyId(AHotKeyId: Integer): TGlobalHotKeyItem;
begin
  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].FHotKeyId = AHotKeyId then
      Exit(FItems[I]);
  end;

  Result := nil;
end;

procedure TGlobalHotKeys.Sync;
begin
  if (FItems = nil) or ([csLoading, csDestroying] * ComponentState <> []) then
    Exit;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].FApplied <> FItems[I].Wanted then
      FItems[I].Release;
  end;

  var LFailed: TArray<Integer> := [];
  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].TryRegister(Self) then
      LFailed := LFailed + [FItems[I].ID];
  end;

  { 알림은 등록을 다 맞춘 뒤에 — 처리기가 항목을 고치거나 지우고, 이 컴포넌트를 없앨 수도 있다 }
  var LAlive := FAlive;
  for var LItemID in LFailed do
  begin
    var LItem := TGlobalHotKeyItem(FItems.FindItemID(LItemID));
    if Assigned(LItem) and (LItem.Status in [ghInUse, ghFailed]) then
      DoRegisterFailed(LItem);

    if not LAlive.Alive then
      Exit;
  end;
end;

procedure TGlobalHotKeys.DoRegisterFailed(AItem: TGlobalHotKeyItem);
begin
  if Assigned(FOnRegisterFailed) then
    FOnRegisterFailed(Self, AItem);
end;

function TGlobalHotKeys.Put(const AName: string; AShortCut: TShortCut; AWinKey: Boolean; const AUnknownText: string;
  const AHandler: TProc): Boolean;
begin
  var LAlive := FAlive;
  var LItemID := -1;

  FItems.BeginUpdate;
  try
    var LItem := FItems.Find(AName);
    if LItem = nil then
    begin
      LItem := FItems.Add;
      LItem.Name := AName;
    end;

    LItemID := LItem.ID;
    LItem.SetKeys(AShortCut, AWinKey, AUnknownText);
    LItem.Handler := AHandler;
    LItem.Enabled := True;
  finally
    FItems.EndUpdate;
  end;

  if not LAlive.Alive then
    Exit(False);

  var LAdded := TGlobalHotKeyItem(FItems.FindItemID(LItemID));
  Result := Assigned(LAdded) and (LAdded.Status in [ghNone, ghRegistered]) and (AUnknownText = '');
end;

function TGlobalHotKeys.Add(const AName: string; AShortCut: TShortCut; const AHandler: TProc): Boolean;
begin
  Result := Put(AName, AShortCut, False, '', AHandler);
end;

function TGlobalHotKeys.Add(const AName, AKeyText: string; const AHandler: TProc): Boolean;
begin
  var LShortCut: TShortCut;
  var LWinKey: Boolean;
  ParseKeyText(AKeyText, LShortCut, LWinKey);

  if LShortCut <> 0 then
    Result := Put(AName, LShortCut, LWinKey, '', AHandler)
  else
    Result := Put(AName, 0, False, AKeyText.Trim, AHandler);
end;

function TGlobalHotKeys.Add(const AName: string; AModifiers, AKey: Cardinal; const AHandler: TProc): Boolean;
begin
  if (AKey = 0) or (AKey > $FF) then
    Exit(Put(AName, 0, False, 'VK ' + UIntToStr(AKey), AHandler));

  var LShortCut := TShortCut(AKey);
  if AModifiers and MOD_ALT <> 0 then
    LShortCut := LShortCut or scAlt;
  if AModifiers and MOD_CTRL <> 0 then
    LShortCut := LShortCut or scCtrl;
  if AModifiers and MOD_SHIFT <> 0 then
    LShortCut := LShortCut or scShift;

  Result := Put(AName, LShortCut, AModifiers and MOD_WIN <> 0, '', AHandler);
end;

function TGlobalHotKeys.Find(const AName: string): TGlobalHotKeyItem;
begin
  Result := FItems.Find(AName);
end;

function TGlobalHotKeys.Remove(const AName: string): Boolean;
begin
  var LItem := FItems.Find(AName);
  Result := Assigned(LItem);
  LItem.Free;
end;

procedure TGlobalHotKeys.Clear;
begin
  FItems.Clear;
end;

function TGlobalHotKeys.Retry: Boolean;
begin
  Sync;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Status in [ghInUse, ghFailed] then
      Exit(False);
  end;

  Result := True;
end;

procedure TGlobalHotKeys.WndProc(var AMessage: TMessage);
begin
  if AMessage.Msg <> WM_HOTKEY then
  begin
    AMessage.Result := DefWindowProc(FHandle, AMessage.Msg, AMessage.WParam, AMessage.LParam);
    Exit;
  end;

  AMessage.Result := 0;
  var LItem := ItemByHotKeyId(Integer(AMessage.WParam));

  { 마지막 일이어야 한다: 처리기가 이 컴포넌트를 없앨 수 있다 }
  if Assigned(LItem) and LItem.Matches(AMessage.LParam) then
    ExecuteItem(LItem);
end;

procedure TGlobalHotKeys.ExecuteItem(AItem: TGlobalHotKeyItem);
begin
  if AItem.FRunning then
    Exit;

  var LAlive := FAlive;
  var LItemID := AItem.ID;
  AItem.FRunning := True;
  try
    try
      RunItem(AItem);
    except
      on E: Exception do
      begin
        { 프로그램이 끝나는 동안에도 메시지는 온다 }
        if Assigned(Vcl.Base.Forms.Application) then
          Vcl.Base.Forms.Application.HandleException(E);
      end;
    end;
  finally
    if LAlive.Alive then
    begin
      var LItem := TGlobalHotKeyItem(FItems.FindItemID(LItemID));
      if Assigned(LItem) then
        LItem.FRunning := False;
    end;
  end;
end;

procedure TGlobalHotKeys.RunItem(AItem: TGlobalHotKeyItem);
begin
  var LAlive := FAlive;
  var LItemID := AItem.ID;

  if Assigned(FOnExecute) then
  begin
    var LHandled := False;
    FOnExecute(Self, AItem, LHandled);
    if LHandled or not LAlive.Alive or (FItems.FindItemID(LItemID) <> AItem) then
      Exit;
  end;

  if Assigned(AItem.Action) then
  begin
    { 켜져 있는지는 액션의 OnUpdate 가 정한다. 그것도 항목을 없앨 수 있다. }
    UpdateItemAction(AItem.Action);
    if not LAlive.Alive or (FItems.FindItemID(LItemID) <> AItem) then
      Exit;

    if Assigned(AItem.Action) then
    begin
      AItem.FActionLink.Snapshot;
      if not AItem.FActionLink.Enabled then
        Exit;
    end;
  end;

  { 처리기는 지역 변수에 담아 부른다 — 실행 중에 항목이 없어져도 끝까지 돈다 }
  var LHandler := AItem.FHandler;
  if Assigned(LHandler) then
  begin
    LHandler();
    Exit;
  end;

  var LOnExecute := AItem.FOnExecute;
  DispatchItemClick(AItem.FActionLink, AItem, LOnExecute);
end;
{$ENDREGION}

var
  GlobalHotKeysResStrings: array[0..1] of TResStringItem;

initialization
  GlobalHotKeysResStrings[0].Res := @SGlobalHotKeyInUse; GlobalHotKeysResStrings[0].Name := 'SGlobalHotKeyInUse';
  GlobalHotKeysResStrings[1].Res := @SGlobalHotKeyUnknownKey; GlobalHotKeysResStrings[1].Name := 'SGlobalHotKeyUnknownKey';
  RegisterLangStrings('Vcl.GlobalHotKeys', GlobalHotKeysResStrings);
  RegisterClasses([TGlobalHotKeys]);

finalization
  FreeAndNil(GInstance);
  UnregisterLangStrings(GlobalHotKeysResStrings);

end.
