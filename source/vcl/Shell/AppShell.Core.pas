/// <summary>
///   Shell core implementation: context (<c>TShellContext</c>) and screen instance and request routing
///   (<c>TAppShell</c>).
/// </summary>
/// <remarks>
///   Knows no UI. The main UI is plugged in with <c>IAppShellView</c> and screen creation with <c>IScreenFactory</c>.
///   Warning: main thread only: calling from a worker thread raises <c>EShellError</c>. Results of asynchronous
///   queries are applied to the shell after the caller hands them to the main thread (no hidden marshaling as Link
///   does: a context change triggers screen updates, so the caller must know when it happens).
///   Warning: notifications isolate exceptions per subscriber, and a cycle of changing again inside a notification is
///   cut at depth 16.
/// </remarks>
unit AppShell.Core;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,    // Warning: before System.Value: so that the enumeration value iscValue of System.Json does not hide IValue (the later unit wins)
  System.Value,
  AppShell.EventBus,
  AppShell.Context,
  AppShell.Intf;
{$ENDREGION}

type
  // The body of the shared context storage is AppShell.Context in core.
  TShellErrorProc = AppShell.Context.TShellErrorProc;
  TShellContext = AppShell.Context.TShellContext;

  /// <summary>Shell core. Used with the main UI and screen creator plugged in.</summary>
  TAppShell = class(TInterfacedObject, IAppShell, IAppShellWindows)
  strict private
    type
      TInstance = class
        Id: Integer;
        ScreenId: string;
        WindowId: Integer;
        Host: IScreenHost;
        Screen: IShellScreen;
        Commands: TArray<string>;
      end;
    var
      FContext: TShellContext;
      FContextIntf: IShellContext;
      FView: IAppShellView;
      FFactory: IScreenFactory;
      FAuthorizer: TScreenAuthorizer;
      FInstances: TObjectDictionary<Integer, TInstance>;
      FOrder: TList<Integer>;
      FWindows: TList<Integer>;
      FNextId: Integer;
      FClosing: TList<Integer>;
    procedure CheckThread;
    function  GetInstance(AInstanceId: Integer): TInstance;
    procedure Forget(AInstanceId: Integer);
    /// <summary>Asks the screen whether it may be closed. Warning: do not call <c>Screen.CanClose</c> directly inside a
    ///   closing method: the temporary interface reference lives until the end of that method and is released only
    ///   after the screen is freed.</summary>
    function  AskClose(AInstanceId: Integer): Boolean;
    /// <summary>Closes without asking: used where CanClose has already been asked (logout, window closing).</summary>
    procedure CloseAsked(AInstanceId: Integer);
  public
    constructor Create(const AView: IAppShellView; const AFactory: IScreenFactory);
    destructor Destroy; override;

    { IAppShell }
    /// <summary>Returns the shell context.</summary>
    function  Context: IShellContext;
    /// <summary>Opens a screen and returns the instance ID. If AWindowId is 0, opens in the main window. Raises an
/// exception if there is no permission or the screen ID is empty.</summary>
    function  OpenScreen(const AScreenId: string; const AParams: IValue = nil; AWindowId: Integer = 0): Integer;
    /// <summary>Closes a screen. If the screen refuses to close, does nothing and returns False.</summary>
    function  CloseScreen(AInstanceId: Integer): Boolean;
    /// <summary>Sends a command to a screen and returns the result. Raises an exception if the command is not
/// declared.</summary>
    function  Request(AInstanceId: Integer; const ACommand: string; const ARequest: IValue = nil): IValue;
    /// <summary>Returns the instance IDs open with the same screen ID, in the order opened.</summary>
    function  FindScreens(const AScreenId: string): TArray<Integer>;
    /// <summary>Returns the screen ID of an instance. An empty string if none.</summary>
    function  ScreenIdOf(AInstanceId: Integer): string;
    /// <summary>Shows a notification to the user.</summary>
    procedure Notify(const AText: string; AKind: TNotifyKind = nkInfo);
    /// <summary>Changes the status bar text of a window. If AWindowId is 0, the main window.</summary>
    procedure SetStatusText(const AText: string; AWindowId: Integer = 0);
    /// <summary>Tells the shell that a screen closed itself. Ignored if the shell is closing it; otherwise forgets the
/// instance.</summary>
    procedure ScreenClosed(AInstanceId: Integer);

    /// <summary>Opens one more work window (§4.6.2). The first window is made in the constructor.</summary>
    function  OpenWindow: Integer;
    /// <summary>Closes a work window. False if any screen of that window refuses to close.</summary>
    function  CloseWindow(AWindowId: Integer): Boolean;
    /// <summary>Open work window IDs (in the order opened). The first element is the main window.</summary>
    function  WindowIds: TArray<Integer>;
    { IAppShellWindows (the rest) }
    /// <summary>Returns the ID of the window the instance belongs to. 0 if none.</summary>
    function  WindowOf(AInstanceId: Integer): Integer;
    /// <summary>Returns the instance IDs belonging to a window.</summary>
    function  ScreensIn(AWindowId: Integer): TArray<Integer>;
    /// <summary>Moves a screen to another open window. If it cannot be moved, the screen stays in the original
/// window.</summary>
    procedure MoveScreen(AInstanceId, ATargetWindowId: Integer);
    /// <summary>Makes the window layout and the screen list per window as a JSON string.</summary>
    function  SaveLayout: string;
    /// <summary>Restores windows and screens from the JSON made by SaveLayout, and returns warning strings for skipped
/// items.</summary>
    function  RestoreLayout(const AJson: string): TArray<string>;
    /// <summary>Number of open screen instances.</summary>
    function  ScreenCount: Integer;
    /// <summary>
    ///   Logout or role switch: closes all screens (asks <c>CanClose</c>) and clears the context. If a screen refuses
    ///   to close, nothing is cleared and False.
    /// </summary>
    function  Logout: Boolean;

    /// <summary>Judges the permission to open a screen. Plug in the screen permissions of the login session.</summary>
    property Authorizer: TScreenAuthorizer read FAuthorizer write FAuthorizer;
    /// <summary>Implementation object of the context. If the interface is enough, use Context.</summary>
    property ContextImpl: TShellContext read FContext;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Types,
  System.Lang;
{$ENDREGION}

resourcestring
  SAppShellCore_18 = 'AppShell: 작업 창 %d 이(가) 없다';
  SAppShellCore_19 = 'AppShell: 작업 창 %d 이(가) 없다';
  SAppShellCore_20 = 'AppShell: 메인 UI 의 화면 호스트가 화면 이동을 지원하지 않는다(IScreenHostTransfer)';
  SAppShellCore_21 = 'AppShell: 메인 UI 가 화면 호스트를 만들지 못했다(%s)';
  SAppShellCore_22 = '화면 %s 을(를) 열지 못했다: %s';

resourcestring
  SAppShellCore_06 = 'AppShell: 메인 UI(IAppShellView)와 화면 생성기(IScreenFactory)가 필요하다';
  SAppShellCore_07 = 'AppShell: 셸은 메인 스레드에서만 다룬다';
  SAppShellCore_08 = 'AppShell: 화면 인스턴스 %d 이(가) 없다(이미 닫혔거나 잘못된 ID)';
  SAppShellCore_09 = 'AppShell: 화면 ID 가 비었다';
  SAppShellCore_10 = 'AppShell: 화면 %s 을(를) 열 권한이 없다';
  SAppShellCore_11 = 'AppShell: 메인 UI 가 화면 호스트를 만들지 못했다(%s)';
  SAppShellCore_12 = 'AppShell: 화면 %s 을(를) 만들지 못했다';
  SAppShellCore_13 = 'AppShell: 화면 %s(인스턴스 %d)은(는) 명령 %s 을(를) 선언하지 않았다';
  SAppShellCore_14 = 'AppShell: 작업 창 %d 이(가) 없다';
  SAppShellCore_15 = 'AppShell: 마지막 작업 창은 닫지 않는다(앱 종료는 Logout 후 메인 UI 가 한다)';
  SAppShellCore_16 = '배치 JSON 이 아니다: ';
  SAppShellCore_17 = '배치 형식(version 1)이 아니다';

function IsMainThread: Boolean;
begin
  Result := TThread.CurrentThread.ThreadID = MainThreadID;
end;

{$REGION 'TAppShell'}
constructor TAppShell.Create(const AView: IAppShellView; const AFactory: IScreenFactory);
begin
  inherited Create;
  if (AView = nil) or (AFactory = nil) then
  begin
    raise EShellError.Create(SRes(@SAppShellCore_06));
  end;
  FView := AView;
  FFactory := AFactory;
  FContext := TShellContext.Create;
  FContextIntf := FContext;
  // 앱 전체가 같은 값을 보게 TShellContext.Current 에 건다(폼·웹 화면·자동화가 셸을 몰라도 닿는다).
  TShellContext.Current := FContextIntf;
  FInstances := TObjectDictionary<Integer, TInstance>.Create([doOwnsValues]);
  FOrder := TList<Integer>.Create;
  FWindows := TList<Integer>.Create;
  FClosing := TList<Integer>.Create;
  FWindows.Add(FView.CreateWindow);
end;

destructor TAppShell.Destroy;
begin
  FClosing.Free;
  FWindows.Free;
  FOrder.Free;
  FInstances.Free;
  if TShellContext.Current = FContextIntf then
  begin
    TShellContext.Current := nil;
  end;

  FContextIntf := nil;
  inherited;
end;

procedure TAppShell.CheckThread;
begin
  if not IsMainThread then
  begin
    raise EShellError.Create(SRes(@SAppShellCore_07));
  end;
end;

function TAppShell.Context: IShellContext;
begin
  Result := FContextIntf;
end;

function TAppShell.GetInstance(AInstanceId: Integer): TInstance;
begin
  if not FInstances.TryGetValue(AInstanceId, Result) then
  begin
    raise EShellError.CreateFmt(SRes(@SAppShellCore_08), [AInstanceId]);
  end;
end;

function TAppShell.OpenScreen(const AScreenId: string; const AParams: IValue; AWindowId: Integer): Integer;
begin
  CheckThread;
  if AScreenId.Trim = '' then
  begin
    raise EShellError.Create(SRes(@SAppShellCore_09));
  end;
  if Assigned(FAuthorizer) and not FAuthorizer(AScreenId) then
  begin
    raise EShellError.CreateFmt(SRes(@SAppShellCore_10), [AScreenId]);
  end;

  var LWin := AWindowId;
  if LWin = 0 then
    LWin := FWindows[0]
  else if FWindows.IndexOf(LWin) < 0 then
    raise EShellError.CreateFmt(SRes(@SAppShellCore_18), [LWin]);

  var LHost := FView.CreateScreenHost(LWin, AScreenId);
  if LHost = nil then
  begin
    raise EShellError.CreateFmt(SRes(@SAppShellCore_11), [AScreenId]);
  end;

  var LScreen: IShellScreen;
  try
    LScreen := FFactory.CreateScreen(AScreenId, LHost, AParams);
  except
    LHost.Close;
    raise;
  end;
  if LScreen = nil then
  begin
    LHost.Close;
    raise EShellError.CreateFmt(SRes(@SAppShellCore_12), [AScreenId]);
  end;

  Inc(FNextId);
  var LInst := TInstance.Create;
  LInst.Id := FNextId;
  LInst.ScreenId := AScreenId;
  LInst.WindowId := LWin;
  LInst.Host := LHost;
  LInst.Screen := LScreen;
  LInst.Commands := LScreen.DeclaredCommands;
  for var I := 0 to High(LInst.Commands) do
    LInst.Commands[I] := LInst.Commands[I].ToUpper;
  FInstances.Add(LInst.Id, LInst);
  FOrder.Add(LInst.Id);
  LScreen.ScreenAttached(Self, LInst.Id);
  LHost.Activate;
  Result := LInst.Id;
end;

procedure TAppShell.Forget(AInstanceId: Integer);
begin
  FOrder.Remove(AInstanceId);
  FInstances.Remove(AInstanceId);
end;

function TAppShell.AskClose(AInstanceId: Integer): Boolean;
begin
  Result := GetInstance(AInstanceId).Screen.CanClose;
end;

function TAppShell.CloseScreen(AInstanceId: Integer): Boolean;
begin
  CheckThread;
  if not AskClose(AInstanceId) then
  begin
    Exit(False);
  end;

  CloseAsked(AInstanceId);
  Result := True;
end;

procedure TAppShell.CloseAsked(AInstanceId: Integer);
begin
  var LInst := GetInstance(AInstanceId);
  { 그릇을 닫으면 화면이 해제되며 ScreenClosed 로 다시 들어올 수 있다 — 그때는 무시한다. }
  FClosing.Add(AInstanceId);
  try
    var LHost := LInst.Host;
    Forget(AInstanceId);
    LHost.Close;
  finally
    FClosing.Remove(AInstanceId);
  end;
end;

procedure TAppShell.ScreenClosed(AInstanceId: Integer);
begin
  CheckThread;
  if FClosing.Contains(AInstanceId) then
  begin
    Exit;
  end;
  Forget(AInstanceId);
end;

function TAppShell.Request(AInstanceId: Integer; const ACommand: string; const ARequest: IValue): IValue;
begin
  CheckThread;
  var LInst := GetInstance(AInstanceId);
  var LCmd := ACommand.ToUpper;
  var LDeclared := False;
  for var LName in LInst.Commands do
  begin
    if LName = LCmd then
    begin
      LDeclared := True;
      Break;
    end;
  end;
  if not LDeclared then
  begin
    raise EShellError.CreateFmt(SRes(@SAppShellCore_13),
      [LInst.ScreenId, AInstanceId, ACommand]);
  end;

  var LRequest := ARequest;
  if LRequest = nil then
    LRequest := TValueObject.Create;
  Result := TValueObject.Create;
  LInst.Screen.HandleCommand(LCmd, LRequest, Result);
end;

function TAppShell.FindScreens(const AScreenId: string): TArray<Integer>;
var
  LList: TList<Integer>;
begin
  LList := TList<Integer>.Create;
  try
    for var LId in FOrder do
      if SameText(FInstances[LId].ScreenId, AScreenId) then
        LList.Add(LId);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TAppShell.ScreenIdOf(AInstanceId: Integer): string;
var
  LInst: TInstance;
begin
  if FInstances.TryGetValue(AInstanceId, LInst) then
    Result := LInst.ScreenId
  else
    Result := '';
end;

procedure TAppShell.Notify(const AText: string; AKind: TNotifyKind);
begin
  CheckThread;
  FView.ShowNotification(AText, AKind);
end;

procedure TAppShell.SetStatusText(const AText: string; AWindowId: Integer);
begin
  CheckThread;
  var LWin := AWindowId;
  if LWin = 0 then
    LWin := FWindows[0];
  FView.SetStatusText(LWin, AText);
end;

function TAppShell.OpenWindow: Integer;
begin
  CheckThread;
  Result := FView.CreateWindow;
  FWindows.Add(Result);
end;

function TAppShell.CloseWindow(AWindowId: Integer): Boolean;
begin
  CheckThread;
  if FWindows.IndexOf(AWindowId) < 0 then
  begin
    raise EShellError.CreateFmt(SRes(@SAppShellCore_14), [AWindowId]);
  end;
  if (FWindows.Count = 1) then
  begin
    raise EShellError.Create(SRes(@SAppShellCore_15));
  end;

  for var LId in FOrder.ToArray do
    if (FInstances[LId].WindowId = AWindowId) and not AskClose(LId) then
      Exit(False);
  // 이미 물었다 — 다시 물으면 저장 확인이 두 번 뜬다.
  for var LId in FOrder.ToArray do
    if FInstances.ContainsKey(LId) and (FInstances[LId].WindowId = AWindowId) then
      CloseAsked(LId);

  FContext.ClearWindow(AWindowId);
  FWindows.Remove(AWindowId);
  FView.CloseWindow(AWindowId);
  Result := True;
end;

function TAppShell.WindowIds: TArray<Integer>;
begin
  Result := FWindows.ToArray;
end;

function TAppShell.WindowOf(AInstanceId: Integer): Integer;
var
  LInst: TInstance;
begin
  if FInstances.TryGetValue(AInstanceId, LInst) then
    Result := LInst.WindowId
  else
    Result := 0;
end;

function TAppShell.ScreensIn(AWindowId: Integer): TArray<Integer>;
var
  L: TList<Integer>;
begin
  L := TList<Integer>.Create;
  try
    for var LId in FOrder do
      if FInstances[LId].WindowId = AWindowId then
        L.Add(LId);
    Result := L.ToArray;
  finally
    L.Free;
  end;
end;

procedure TAppShell.MoveScreen(AInstanceId, ATargetWindowId: Integer);
var
  LTransfer: IScreenHostTransfer;
begin
  CheckThread;
  var LInst := GetInstance(AInstanceId);
  if FWindows.IndexOf(ATargetWindowId) < 0 then
    raise EShellError.CreateFmt(SRes(@SAppShellCore_19), [ATargetWindowId]);
  if LInst.WindowId = ATargetWindowId then
    Exit;
  if not Supports(LInst.Host, IScreenHostTransfer, LTransfer) then
    raise EShellError.Create(SRes(@SAppShellCore_20));

  var LNew := FView.CreateScreenHost(ATargetWindowId, LInst.ScreenId);
  if LNew = nil then
    raise EShellError.CreateFmt(SRes(@SAppShellCore_21), [LInst.ScreenId]);
  try
    LTransfer.TransferTo(LNew);
  except
    LNew.Close;   // 옮기지 못했다 — 화면은 옛 그릇에 그대로 있다
    raise;
  end;
  LInst.Host := LNew;
  LInst.WindowId := ATargetWindowId;
  LNew.Activate;
end;

function TAppShell.SaveLayout: string;
var
  LLayout: IAppShellViewLayout;
begin
  CheckThread;
  var LHasLayout := Supports(FView, IAppShellViewLayout, LLayout);
  var O := TJsonObject.Create;
  try
    O.I['version'] := 1;
    var LWins := O.A['windows'];
    for var LWin in FWindows do
    begin
      var W := LWins.AddObject;
      if LHasLayout then
      begin
        var P := LLayout.GetPlacement(LWin);
        var PO := W.O['placement'];
        PO.I['left'] := P.Left;
        PO.I['top'] := P.Top;
        PO.I['width'] := P.Width;
        PO.I['height'] := P.Height;
        PO.B['maximized'] := P.Maximized;
      end;
      var LScreens := W.A['screens'];
      for var LId in ScreensIn(LWin) do
        LScreens.AddObject.S['screenId'] := FInstances[LId].ScreenId;
    end;
    Result := O.ToJSON(False);
  finally
    O.Free;
  end;
end;

function TAppShell.RestoreLayout(const AJson: string): TArray<string>;
var
  LLayout: IAppShellViewLayout;
  LWarn: TList<string>;
  LRoot: TJsonBaseObject;
begin
  CheckThread;
  LWarn := TList<string>.Create;
  try
    try
      LRoot := TJsonBaseObject.Parse(AJson);
    except
      on E: Exception do
      begin
        LWarn.Add(SRes(@SAppShellCore_16) + E.Message);
        Exit(LWarn.ToArray);
      end;
    end;
    try
      if not (LRoot is TJsonObject) or (TJsonObject(LRoot).I['version'] <> 1) then
      begin
        LWarn.Add(SRes(@SAppShellCore_17));
        Exit(LWarn.ToArray);
      end;
      var LHasLayout := Supports(FView, IAppShellViewLayout, LLayout);
      var LAreas: TArray<TRect> := nil;
      if LHasLayout then
        LAreas := LLayout.MonitorWorkAreas;
      var LWins := TJsonObject(LRoot).A['windows'];
      for var I := 0 to LWins.Count - 1 do
      begin
        var W := LWins.O[I];
        var LWin: Integer;
        if I = 0 then
          LWin := FWindows[0]
        else
          LWin := OpenWindow;
        if LHasLayout and W.Contains('placement') then
        begin
          var PO := W.O['placement'];
          LLayout.SetPlacement(LWin, FitPlacement(TShellWindowPlacement.Make(PO.I['left'], PO.I['top'],
            PO.I['width'], PO.I['height'], PO.B['maximized']), LAreas));
        end;
        var LScreens := W.A['screens'];
        for var J := 0 to LScreens.Count - 1 do
        begin
          var LScreenId := LScreens.O[J].S['screenId'];
          try
            OpenScreen(LScreenId, nil, LWin);
          except
            on E: Exception do
              LWarn.Add(Format(SRes(@SAppShellCore_22), [LScreenId, E.Message]));
          end;
        end;
      end;
    finally
      LRoot.Free;
    end;
    Result := LWarn.ToArray;
  finally
    LWarn.Free;
  end;
end;

function TAppShell.ScreenCount: Integer;
begin
  Result := FInstances.Count;
end;

function TAppShell.Logout: Boolean;
begin
  CheckThread;
  { 먼저 모두에게 묻고, 하나라도 거부하면 아무것도 하지 않는다 — 반쯤 닫힌 채 앞 사용자 상태가
    남는 것이 가장 나쁘다. }
  for var LId in FOrder.ToArray do
    if not AskClose(LId) then
      Exit(False);

  // 이미 물었다 — 다시 물으면 저장 확인이 두 번 뜬다.
  for var LId in FOrder.ToArray do
    if FInstances.ContainsKey(LId) then
      CloseAsked(LId);
  FContext.ClearAll;
  Result := True;
end;
{$ENDREGION}

var
  CoreResStrings: array[0..16] of TResStringItem;

initialization
  CoreResStrings[0].Res := @SAppShellCore_18; CoreResStrings[0].Name := 'SAppShellCore_18';
  CoreResStrings[1].Res := @SAppShellCore_19; CoreResStrings[1].Name := 'SAppShellCore_19';
  CoreResStrings[2].Res := @SAppShellCore_20; CoreResStrings[2].Name := 'SAppShellCore_20';
  CoreResStrings[3].Res := @SAppShellCore_21; CoreResStrings[3].Name := 'SAppShellCore_21';
  CoreResStrings[4].Res := @SAppShellCore_22; CoreResStrings[4].Name := 'SAppShellCore_22';
  CoreResStrings[5].Res := @SAppShellCore_06; CoreResStrings[5].Name := 'SAppShellCore_06';
  CoreResStrings[6].Res := @SAppShellCore_07; CoreResStrings[6].Name := 'SAppShellCore_07';
  CoreResStrings[7].Res := @SAppShellCore_08; CoreResStrings[7].Name := 'SAppShellCore_08';
  CoreResStrings[8].Res := @SAppShellCore_09; CoreResStrings[8].Name := 'SAppShellCore_09';
  CoreResStrings[9].Res := @SAppShellCore_10; CoreResStrings[9].Name := 'SAppShellCore_10';
  CoreResStrings[10].Res := @SAppShellCore_11; CoreResStrings[10].Name := 'SAppShellCore_11';
  CoreResStrings[11].Res := @SAppShellCore_12; CoreResStrings[11].Name := 'SAppShellCore_12';
  CoreResStrings[12].Res := @SAppShellCore_13; CoreResStrings[12].Name := 'SAppShellCore_13';
  CoreResStrings[13].Res := @SAppShellCore_14; CoreResStrings[13].Name := 'SAppShellCore_14';
  CoreResStrings[14].Res := @SAppShellCore_15; CoreResStrings[14].Name := 'SAppShellCore_15';
  CoreResStrings[15].Res := @SAppShellCore_16; CoreResStrings[15].Name := 'SAppShellCore_16';
  CoreResStrings[16].Res := @SAppShellCore_17; CoreResStrings[16].Name := 'SAppShellCore_17';
  RegisterLangStrings('AppShell.Core', CoreResStrings);

finalization
  UnregisterLangStrings(CoreResStrings);

end.
