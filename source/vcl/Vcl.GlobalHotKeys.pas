/// <summary>
///   Global hot key component. Runs a task when the set key is pressed even if the app is in the background.
/// </summary>
/// <remarks>
///   <para>Put it on a form and add entries to <c>Items</c>, or use it right from code:</para>
///   <code>
///   if not GlobalHotKeys1.Add('show', 'Ctrl+Alt+S', procedure begin Show; end) then
///     ShowMessage(GlobalHotKeys1.Find('show').ErrorText);
///
///   TGlobalHotKeys.Instance.Add('show', MOD_ALT, VK_F2, procedure begin Show; end);
///   </code>
///
///   <para><b>It runs even while a modal window is up.</b> A global hot key is received regardless of which window of
///   the app is in front. To block it, set <c>AHandled := True</c> in the component's <c>OnExecute</c>. However, while
///   one entry's task is running (while a dialog it opened is up), pressing the same entry again is discarded -
///   dialogs do not pile up.</para>
///   <para><b>Not registered at design time.</b> The IDE does not take the key while the designer is running.</para>
///   <para>Warning: registration and execution happen on the thread that first registered. Use it from the main thread
///   only.</para>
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
  { Modifiers of Add. Same values as Windows MOD_*. }
  MOD_NONE  = 0;
  MOD_ALT   = 1;
  MOD_CTRL  = 2;
  MOD_SHIFT = 4;
  MOD_WIN   = 8;

type
  TGlobalHotKeys = class;
  TGlobalHotKeyItem = class;

  /// <summary>Registration state of an entry.</summary>
  TGlobalHotKeyStatus = (
    /// <summary>Not registered - it is off, has no key, or it is design time.</summary>
    ghNone,
    /// <summary>Registered.</summary>
    ghRegistered,
    /// <summary>The key is already used by another program or another entry of this program.</summary>
    ghInUse,
    /// <summary>Could not be registered for another reason. See <see cref="TGlobalHotKeyItem.ErrorText"/>.</summary>
    ghFailed
  );

  /// <summary>Event that reports one entry.</summary>
  TGlobalHotKeyEvent = procedure(ASender: TObject; AItem: TGlobalHotKeyItem) of object;

  /// <summary>Common event when a hot key is pressed.</summary>
  /// <param name="AHandled">Set to <c>True</c> to not run the entry's task.</param>
  TGlobalHotKeyExecuteEvent = procedure(ASender: TObject; AItem: TGlobalHotKeyItem; var AHandled: Boolean) of object;

  /// <summary>One global hot key.</summary>
  /// <remarks>
  ///   Runs only one task - the procedure given by the code's <c>Add</c>, else <c>OnExecute</c>, else
  ///   <c>Action</c>. If the linked action is disabled (<c>Enabled = False</c>) none of them runs; the key stays
  ///   registered meanwhile. To give the key to another program, turn off the entry's <c>Enabled</c>.
  /// </remarks>
  TGlobalHotKeyItem = class(TCollectionItem)
  private
    FActionLink: TItemActionLink;
    { The combination last tried to register (value of Wanted). 0 means never tried. }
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
    { Text received as KeyText that could not be parsed }
    FUnknownText: string;
    { Window that received the registration. 0 means not registered. }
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
    { Tries to register. True if it failed for the first time with this combination. }
    function  TryRegister(AHotKeys: TGlobalHotKeys): Boolean;
    { The combination that should be registered now: low 16 bits the key, high 16 bits MOD_*. 0 if nothing to
      register. }
    function  Wanted: Cardinal;
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;

    /// <summary>Uses the shortcut received by the input field as this entry's key and returns the registration result
/// into the field's <c>Status</c>.</summary>
    /// <returns><c>False</c> if it could not be registered. <c>True</c> with no badge if not registered because the
    /// component or entry is off.</returns>
    function  ApplyFrom(AEdit: TKeyCaptureEdit): Boolean;
    /// <summary>Runs the task exactly as when pressed.</summary>
    procedure Execute;
    /// <summary>Shows this entry's key and registration state in the input field.</summary>
    procedure ShowIn(AEdit: TKeyCaptureEdit);

    /// <summary>Windows error number of the failed registration. 0 if it did not fail.</summary>
    property ErrorCode: Cardinal read FErrorCode;
    /// <summary>Why it could not be registered. Empty string if it did not fail.</summary>
    property ErrorText: string read GetErrorText;
    /// <summary>Task given in code. If present it runs instead of <c>OnExecute</c> and <c>Action</c>.</summary>
    property Handler: TProc read FHandler write FHandler;
    /// <summary>Number that arrives as the <c>wParam</c> of <c>WM_HOTKEY</c>. 0 if never registered.</summary>
    property HotKeyId: Integer read FHotKeyId;
    /// <summary>
    ///   Shortcut text including the Win key (<c>'Win+Ctrl+Shift+K'</c>). Takes the text of
    ///   <c>TKeyCaptureEdit.Shortcut</c> as is.
    /// </summary>
    /// <remarks>Putting in text that cannot be parsed gives <c>ghFailed</c> without an exception.</remarks>
    property KeyText: string read GetKeyText write SetKeyText;
    /// <summary>Whether it is registered now.</summary>
    property Registered: Boolean read GetRegistered;
    /// <summary>Registration state.</summary>
    property Status: TGlobalHotKeyStatus read FStatus;
  published
    /// <summary>Action to run when pressed.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>Turning it off unregisters.</summary>
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    /// <summary>Name for finding the entry. Case insensitive.</summary>
    property Name: string read FName write SetName;
    /// <summary>Whether to repeat while held. If off it runs once per press (<c>MOD_NOREPEAT</c>).</summary>
    property Repeats: Boolean read FRepeats write SetRepeats default False;
    /// <summary>Shortcut. The Win key is not held here - <see cref="WinKey"/>.</summary>
    /// <remarks>
    ///   Warning: registering a letter key without modifiers means that letter cannot be typed in any program.
    /// </remarks>
    property ShortCut: TShortCut read FShortCut write SetShortCut default 0;
    /// <summary>Whether it is a combination pressed with the Win key.</summary>
    /// <remarks>Warning: combinations used by Windows, such as <c>Win+L</c>, are not registered.</remarks>
    property WinKey: Boolean read FWinKey write SetWinKey default False;

    /// <summary>When pressed. The sender is this entry.</summary>
    property OnExecute: TNotifyEvent read FOnExecute write FOnExecute;
  end;

  /// <summary>Global hot key list.</summary>
  /// <remarks>When changing the keys of several entries at once, wrap with <c>BeginUpdate</c> and
  /// <c>EndUpdate</c>. Swapping keys does not collide.</remarks>
  TGlobalHotKeyItems = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TGlobalHotKeyItem;
    procedure SetItem(AIndex: Integer; AValue: TGlobalHotKeyItem);
  protected
    procedure Notify(AItem: TCollectionItem; AAction: TCollectionNotification); override;
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>Adds an empty entry at the end.</summary>
    function  Add: TGlobalHotKeyItem;
    /// <summary>Finds by name. <c>nil</c> if none or the name is empty.</summary>
    function  Find(const AName: string): TGlobalHotKeyItem;
    property Items[AIndex: Integer]: TGlobalHotKeyItem read GetItem write SetItem; default;
  end;

  /// <summary>Component that registers global hot keys and runs tasks when pressed.</summary>
  /// <remarks>
  ///   A running handler may delete entries or destroy this component. Exceptions of handlers go to
  ///   <c>Application.HandleException</c>.
  /// </remarks>
  TGlobalHotKeys = class(TComponent)
  private
    FActive: Boolean;
    { Checks on return whether the handler destroyed this component }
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
    { Fits the registration to what the entries want: registers after unregistering everything that changed }
    procedure Sync;
    procedure WndProc(var AMessage: TMessage);
  protected
    procedure Loaded; override;
    /// <summary>When an entry could not be registered.</summary>
    procedure DoRegisterFailed(AItem: TGlobalHotKeyItem); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Adds and registers a hot key. If the name exists, changes that entry's key and task (the old registration
/// is removed).</summary>
    /// <param name="AName">Name. Case insensitive.</param>
    /// <param name="AShortCut">Shortcut (<c>TextToShortCut</c>, <c>Vcl.ShortCuts.ShortCut</c>).</param>
    /// <param name="AHandler">Task to do when pressed.</param>
    /// <returns>
    ///   <c>False</c> if it could not be registered. The entry remains and the reason is in
    ///   <c>Find(AName).ErrorText</c>. <c>True</c> if <c>Active</c> is off; it registers when turned on.
    /// </returns>
    function  Add(const AName: string; AShortCut: TShortCut; const AHandler: TProc): Boolean; overload;
    /// <summary>Gives the shortcut as text (<c>'Win+Shift+K'</c>, <c>TKeyCaptureEdit.Shortcut</c>).</summary>
    function  Add(const AName, AKeyText: string; const AHandler: TProc): Boolean; overload;
    /// <summary>Gives the shortcut as Windows values (<c>MOD_ALT or MOD_CTRL</c>, <c>VK_F2</c>).</summary>
    function  Add(const AName: string; AModifiers, AKey: Cardinal; const AHandler: TProc): Boolean; overload;
    /// <summary>Removes all entries and unregisters.</summary>
    procedure Clear;
    /// <summary>Finds by name. <c>nil</c> if none.</summary>
    function  Find(const AName: string): TGlobalHotKeyItem;
    /// <summary>Removes an entry and unregisters it.</summary>
    /// <returns><c>False</c> if there is no such name.</returns>
    function  Remove(const AName: string): Boolean;
    /// <summary>Tries again to register entries that failed. Call after the program using the key has ended.</summary>
    /// <returns><c>True</c> if no unregistered entry remains.</returns>
    function  Retry: Boolean;

    /// <summary>Number of items.</summary>
    property Count: Integer read GetCount;
    /// <summary>Hidden window that receives <c>WM_HOTKEY</c>. Created when first asked.</summary>
    property Handle: HWND read GetHandle;
    /// <summary>The one shared by the app. Created at first use and destroyed when the program ends.</summary>
    class property Instance: TGlobalHotKeys read GetInstance;
  published
    /// <summary>Turning it off unregisters all entries; turning it on registers them again.</summary>
    property Active: Boolean read FActive write SetActive default True;
    /// <summary>Hot key list.</summary>
    property Items: TGlobalHotKeyItems read FItems write SetItems;

    /// <summary>When any entry is pressed, before that entry does its task.</summary>
    property OnExecute: TGlobalHotKeyExecuteEvent read FOnExecute write FOnExecute;
    /// <summary>When an entry could not be registered. Failures from retrying the same key are not reported.</summary>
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
