/// <summary>
///   셸 코어 구현 — 컨텍스트(<c>TShellContext</c>)와 화면 인스턴스·요청 라우팅(<c>TAppShell</c>).
/// </summary>
/// <remarks>
///   UI 를 모른다. 메인 UI 는 <c>IAppShellView</c>, 화면 생성은 <c>IScreenFactory</c> 로 꽂는다.
///   주의: 메인 스레드 전용 — 작업 스레드에서 부르면 <c>EShellError</c>. 비동기 조회 결과는
///   호출 측이 메인 스레드로 넘긴 뒤 셸에 반영한다(Link 처럼 몰래 마샬링하지 않는다 — 컨텍스트
///   변경은 화면 갱신을 부르므로 언제 일어나는지 호출 측이 알아야 한다).
///   주의: 통지는 구독자별로 예외를 격리하고, 통지 안에서 다시 바꾸는 순환은 깊이 16 에서 끊는다.
/// </remarks>
unit AppShell.Core;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,    // 주의: System.Value 앞 — System.Json 의 열거값 iscValue 가 IValue 를 가리지 않게(뒤에 온 유닛이 이긴다)
  System.Value,
  AppShell.EventBus,
  AppShell.Context,
  AppShell.Intf;
{$ENDREGION}

type
  // 공유 컨텍스트 저장소의 본체는 core 의 AppShell.Context 다.
  TShellErrorProc = AppShell.Context.TShellErrorProc;
  TShellContext = AppShell.Context.TShellContext;

  /// <summary>셸 코어. 메인 UI·화면 생성기를 꽂아 쓴다.</summary>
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
    /// <summary>화면에 닫아도 되는지 묻는다. 주의: 닫는 메서드 안에서 <c>Screen.CanClose</c> 를 바로 부르지 않는다 —
    ///   임시 인터페이스 참조가 그 메서드 끝까지 살아, 화면이 해제된 뒤에야 풀린다.</summary>
    function  AskClose(AInstanceId: Integer): Boolean;
    /// <summary>묻지 않고 닫는다 — CanClose 를 이미 물은 자리(로그아웃·창 닫기)에서 쓴다.</summary>
    procedure CloseAsked(AInstanceId: Integer);
  public
    constructor Create(const AView: IAppShellView; const AFactory: IScreenFactory);
    destructor Destroy; override;

    { IAppShell }
    /// <summary>셸 컨텍스트를 돌려준다.</summary>
    function  Context: IShellContext;
    /// <summary>화면을 열고 인스턴스 ID 를 돌려준다. AWindowId 가 0 이면 주 창에 연다. 권한이 없거나 화면 ID 가 비었으면 예외를 낸다.</summary>
    function  OpenScreen(const AScreenId: string; const AParams: IValue = nil; AWindowId: Integer = 0): Integer;
    /// <summary>화면을 닫는다. 화면이 닫기를 거부하면 아무것도 하지 않고 False 를 돌려준다.</summary>
    function  CloseScreen(AInstanceId: Integer): Boolean;
    /// <summary>화면에 명령을 보내고 결과를 돌려준다. 명령이 선언되지 않았으면 예외를 낸다.</summary>
    function  Request(AInstanceId: Integer; const ACommand: string; const ARequest: IValue = nil): IValue;
    /// <summary>같은 화면 ID 로 열린 인스턴스 ID 를 연 순서대로 돌려준다.</summary>
    function  FindScreens(const AScreenId: string): TArray<Integer>;
    /// <summary>인스턴스의 화면 ID 를 돌려준다. 없으면 빈 문자열이다.</summary>
    function  ScreenIdOf(AInstanceId: Integer): string;
    /// <summary>사용자에게 알림을 보인다.</summary>
    procedure Notify(const AText: string; AKind: TNotifyKind = nkInfo);
    /// <summary>창의 상태 표시줄 텍스트를 바꾼다. AWindowId 가 0 이면 주 창이다.</summary>
    procedure SetStatusText(const AText: string; AWindowId: Integer = 0);
    /// <summary>화면이 스스로 닫혔을 때 셸에 알린다. 셸이 닫는 중이면 무시하고, 아니면 인스턴스를 잊는다.</summary>
    procedure ScreenClosed(AInstanceId: Integer);

    /// <summary>작업 창을 하나 더 띄운다(§4.6.2). 첫 창은 생성자에서 만든다.</summary>
    function  OpenWindow: Integer;
    /// <summary>작업 창을 닫는다. 그 창의 화면이 하나라도 닫기를 거부하면 False.</summary>
    function  CloseWindow(AWindowId: Integer): Boolean;
    /// <summary>열린 작업 창 ID(연 순서). 첫 원소가 주 창.</summary>
    function  WindowIds: TArray<Integer>;
    { IAppShellWindows(나머지) }
    /// <summary>인스턴스가 속한 창 ID 를 돌려준다. 없으면 0 이다.</summary>
    function  WindowOf(AInstanceId: Integer): Integer;
    /// <summary>창에 속한 인스턴스 ID 를 돌려준다.</summary>
    function  ScreensIn(AWindowId: Integer): TArray<Integer>;
    /// <summary>화면을 다른 열린 창으로 옮긴다. 옮기지 못하면 화면은 원래 창에 남는다.</summary>
    procedure MoveScreen(AInstanceId, ATargetWindowId: Integer);
    /// <summary>창 배치와 창별 화면 목록을 JSON 문자열로 만든다.</summary>
    function  SaveLayout: string;
    /// <summary>SaveLayout 이 만든 JSON 으로 창과 화면을 복원하고, 건너뛴 항목의 경고 문자열을 돌려준다.</summary>
    function  RestoreLayout(const AJson: string): TArray<string>;
    /// <summary>열린 화면 인스턴스 수.</summary>
    function  ScreenCount: Integer;
    /// <summary>
    ///   로그아웃·역할 전환: 모든 화면을 닫고(<c>CanClose</c> 를 묻는다) 컨텍스트를 비운다.
    ///   닫기를 거부한 화면이 있으면 아무것도 비우지 않고 False.
    /// </summary>
    function  Logout: Boolean;

    /// <summary>화면 열기 권한 판정. 로그인 세션의 화면 권한을 꽂는다.</summary>
    property Authorizer: TScreenAuthorizer read FAuthorizer write FAuthorizer;
    /// <summary>컨텍스트의 구현 객체. 인터페이스로 충분하면 Context 를 쓴다.</summary>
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
