/// <summary>
///   폼 안 대화상자 — 폼(또는 그 안의 판) 위에 그려 두고, 대화상자처럼 띄운다.
/// </summary>
/// <remarks>
///   레거시 코드가 폼에 패널을 넣어 두고 <c>Visible</c> 로 켜고 끄며 대화상자처럼 쓰던 것을 공식으로 대신한다. 그 편법이 퍼진
///   까닭은 디자이너에서 그 자리에 바로 그릴 수 있어서다 — 그 편의는 그대로 두고 동작만 대화상자답게 한다:
///   <list type="bullet">
///     <item>디자인할 때는 패널이다. 실행하면 숨은 채로 시작한다.</item>
///     <item>띄우면 <b>부모</b>(놓인 자리)를 어둡게 덮고 가운데에 뜬다. 부모의 다른 컨트롤은 입력을 받지 않는다 — 폼에 놓으면
///       폼 전체, 워크스페이스의 화면 하나에 놓으면 그 화면만 막고 다른 탭은 그대로 쓴다.</item>
///     <item>Esc 는 취소(안에 Cancel 단추가 있으면 그것이 먼저). Enter 는 안의 Default 단추.</item>
///     <item>안의 <c>TButton</c>·<c>TDialogFooter</c> 단추의 <c>ModalResult</c> 는 폼이 아니라 이 대화상자가 받는다
///       (<see cref="IModalScope"/>).</item>
///   </list>
///   <c>ShowModal</c> 은 결과가 날 때까지 기다린다(메시지는 계속 돈다). 기다리지 않으려면 <c>Open(콜백)</c>.
///   주의: 검증 후 거부는 대화상자의 <c>ModalResult</c> 로 — 핸들러에서 <c>dlgX.ModalResult := mrNone</c>
///     (폼의 <c>ModalResult</c> 가 아니다). <c>OnCloseQuery</c> 로 막아도 된다.
///   주의: VCL <c>TButton</c> 은 이 계약을 모른다 — 폼의 <c>ModalResult</c> 를 세운다. 안에는 SC 단추를 쓴다.
///   주의: 부모 밖(같은 폼의 다른 판)의 컨트롤은 막지 않는다 — 막을 범위가 곧 놓은 자리다.
/// </remarks>
unit Vcl.InlineDialog;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Panel;
{$ENDREGION}

type
  /// <summary>닫기 전에 묻는다. <c>ACanClose := False</c> 면 닫지 않고 그대로 둔다.</summary>
  TInlineDialogCloseQuery = procedure(Sender: TObject; AResult: TModalResult; var ACanClose: Boolean) of object;

  /// <summary>폼 안 대화상자. 그리는 법은 패널과 같고, 띄우는 법은 대화상자와 같다.</summary>
  [ComponentPlatforms(pfidWindows)]
  TInlineDialog = class(TPanel, IModalScope)
  strict private
    FBackdrop: TCustomWinControl;
    FModalResult: TModalResult;
    FOpen: Boolean;
    FModal: Boolean;
    FAlive: PBoolean;
    FOnDone: TProc<TModalResult>;
    FDisabled: TList<TControl>;
    FPrevFocus: TWinControl;
    FBackdropOpacity: Byte;
    FOnCloseQuery: TInlineDialogCloseQuery;
    FOnOpen: TNotifyEvent;
    FOnClose: TNotifyEvent;
    procedure SetModalResult(AValue: TModalResult);
    procedure SetScopeModalResult(AValue: TModalResult);
    procedure DoOpen;
    function TryFinish: Boolean;
    procedure Recenter;
    procedure BackdropResized(Sender: TObject);
    procedure CMDialogKey(var Message: TCMDialogKey); message CM_DIALOGKEY;
    procedure WMSCCloseCheck(var Message: TMessage); message WM_USER + 101;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>띄우고 결과가 날 때까지 기다린다.</summary>
    /// <returns>닫은 결과. 폼이 먼저 사라지거나 앱이 끝나면 <c>mrCancel</c>.</returns>
    function ShowModal: TModalResult;
    /// <summary>띄우고 바로 돌아온다. 닫히면 <paramref name="AOnClose"/> 가 결과를 받는다.</summary>
    procedure Open(const AOnClose: TProc<TModalResult> = nil);
    /// <summary>결과를 주고 닫는다(<c>OnCloseQuery</c> 가 막을 수 있다).</summary>
    procedure Close(AResult: TModalResult = mrCancel);
    /// <summary>떠 있는가.</summary>
    property IsOpen: Boolean read FOpen;
    /// <summary>결과. <c>mrNone</c> 이 아닌 값을 넣으면 닫는다 — 단추의 <c>ModalResult</c> 가 여기로 온다.</summary>
    property ModalResult: TModalResult read FModalResult write SetModalResult;
  published
    /// <summary>덮개의 어두운 정도(0~255).</summary>
    property BackdropOpacity: Byte read FBackdropOpacity write FBackdropOpacity default 96;
    /// <summary>닫기 전에 묻는다.</summary>
    property OnCloseQuery: TInlineDialogCloseQuery read FOnCloseQuery write FOnCloseQuery;
    /// <summary>띄운 뒤.</summary>
    property OnOpen: TNotifyEvent read FOnOpen write FOnOpen;
    /// <summary>닫은 뒤.</summary>
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
  end;

implementation

const
  WM_SC_CLOSE_CHECK = WM_USER + 101;
  PW_CLIENTONLY = 1;
  { Windows 8.1 이상 — DirectComposition·WebView 같은 내용까지 그린다. }
  PW_RENDERFULLCONTENT = 2;

{ Winapi.Windows 가 선언하지 않는다. }
function PrintWindow(AHwnd: HWND; ADC: HDC; AFlags: UINT): BOOL; stdcall; external user32 name 'PrintWindow';

type
  { 부모를 찍은 그림을 어둡게 그려 덮는다 — 부모의 다른 컨트롤을 가리고 클릭을 받는다. }
  TInlineBackdrop = class(TCustomWinControl)
  strict private
    FShot: TBitmap;
    FDim: TColor;
    procedure WMEraseBkgnd(var Message: TWMEraseBkgnd); message WM_ERASEBKGND;
  protected
    procedure Paint; override;
    procedure Resize; override;
  public
    OnResized: TNotifyEvent;
    destructor Destroy; override;
    procedure Capture(AHost: TWinControl; AOpacity: Byte);

  public
    function AutomationKind: TAutomationKind; override;
  end;

{$REGION 'TInlineBackdrop'}
destructor TInlineBackdrop.Destroy;
begin
  FShot.Free;
  inherited;
end;

procedure TInlineBackdrop.Capture(AHost: TWinControl; AOpacity: Byte);
begin
  FreeAndNil(FShot);
  var LW := AHost.ClientWidth;
  var LH := AHost.ClientHeight;
  var LRgb := ColorToRGB(AHost.Brush.Color);
  FDim := RGB(GetRValue(LRgb) * (255 - AOpacity) div 255, GetGValue(LRgb) * (255 - AOpacity) div 255,
    GetBValue(LRgb) * (255 - AOpacity) div 255);
  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  FShot := TBitmap.Create;
  FShot.PixelFormat := pf32bit;
  FShot.SetSize(LW, LH);
  { 주의: 화면에서 베끼지 않는다 — 다른 창에 가려진 부분까지 베낀다. 창이 스스로 그리게 한다. }
  PrintWindow(AHost.Handle, FShot.Canvas.Handle, PW_CLIENTONLY or PW_RENDERFULLCONTENT);

  var LBlack := TBitmap.Create;
  try
    LBlack.PixelFormat := pf32bit;
    LBlack.SetSize(1, 1);
    LBlack.Canvas.Pixels[0, 0] := clBlack;
    var LBlend: TBlendFunction;
    LBlend.BlendOp := AC_SRC_OVER;
    LBlend.BlendFlags := 0;
    LBlend.SourceConstantAlpha := AOpacity;
    LBlend.AlphaFormat := 0;
    Winapi.Windows.AlphaBlend(FShot.Canvas.Handle, 0, 0, LW, LH, LBlack.Canvas.Handle, 0, 0, 1, 1, LBlend);
  finally
    LBlack.Free;
  end;
end;

procedure TInlineBackdrop.WMEraseBkgnd(var Message: TWMEraseBkgnd);
begin
  Message.Result := 1;
end;

procedure TInlineBackdrop.Paint;
begin
  Canvas.Brush.Color := FDim;
  if Assigned(FShot) then
  begin
    Canvas.Draw(0, 0, FShot);
    { 띄운 뒤 부모가 커졌으면 그림 밖은 같은 어둠으로 채운다. }
    Canvas.FillRect(Rect(FShot.Width, 0, ClientWidth, ClientHeight));
    Canvas.FillRect(Rect(0, FShot.Height, FShot.Width, ClientHeight));
  end
  else
  begin
    Canvas.FillRect(ClientRect);
  end;
end;

procedure TInlineBackdrop.Resize;
begin
  inherited;
  if Assigned(OnResized) then
  begin
    OnResized(Self);
  end;
end;
{$ENDREGION}

{$REGION 'TInlineDialog'}
constructor TInlineDialog.Create(AOwner: TComponent);
begin
  inherited;
  FBackdropOpacity := 96;
  FDisabled := TList<TControl>.Create;
end;

destructor TInlineDialog.Destroy;
begin
  { 기다리는 ShowModal 에게 알린다 — 이 객체의 필드를 더 읽지 않게. }
  if Assigned(FAlive) then
  begin
    FAlive^ := False;
  end;

  if Assigned(FPrevFocus) then
  begin
    FPrevFocus.RemoveFreeNotification(Self);
  end;

  for var C in FDisabled do
  begin
    C.RemoveFreeNotification(Self);
  end;

  FDisabled.Free;
  inherited;
end;

procedure TInlineDialog.Loaded;
begin
  inherited;
  { 실행하면 숨은 채로 시작한다 — 디자이너에서는 패널처럼 보인다. }
  if not (csDesigning in ComponentState) then
  begin
    Visible := False;
  end;
end;

procedure TInlineDialog.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FPrevFocus then
  begin
    FPrevFocus := nil;
  end;

  if Assigned(FDisabled) and (AComponent is TControl) then
  begin
    FDisabled.Remove(TControl(AComponent));
  end;

  if AComponent = FBackdrop then
  begin
    FBackdrop := nil;
  end;
end;

procedure TInlineDialog.Recenter;
begin
  if not Assigned(Parent) then
  begin
    Exit;
  end;

  SetBounds((Parent.ClientWidth - Width) div 2, (Parent.ClientHeight - Height) div 2, Width, Height);
end;

procedure TInlineDialog.BackdropResized(Sender: TObject);
begin
  Recenter;
end;

procedure TInlineDialog.DoOpen;
begin
  var LHost := Parent;
  if not Assigned(LHost) then
  begin
    raise EInvalidOperation.CreateFmt('%s: Parent', [Name]);
  end;

  var LForm := GetParentForm(Self);
  FPrevFocus := nil;
  if Assigned(LForm) and Assigned(LForm.ActiveControl) then
  begin
    FPrevFocus := LForm.ActiveControl;
    FPrevFocus.FreeNotification(Self);
  end;

  { 덮개 — 부모를 찍어 두고 덮는다. 찍는 동안 이 대화상자는 숨어 있다. }
  Visible := False;
  var LBackdrop := TInlineBackdrop.Create(Self);
  LBackdrop.Parent := LHost;
  LBackdrop.SetBounds(0, 0, LHost.ClientWidth, LHost.ClientHeight);
  LBackdrop.Anchors := [akLeft, akTop, akRight, akBottom];
  LBackdrop.Capture(LHost, FBackdropOpacity);
  LBackdrop.OnResized := BackdropResized;
  FBackdrop := LBackdrop;
  FBackdrop.FreeNotification(Self);

  { 부모의 다른 컨트롤은 입력을 받지 않게 — 키보드(Tab·단축 단추)까지 막으려면 가리는 것만으로는 모자란다. }
  FDisabled.Clear;
  for var I := 0 to LHost.ControlCount - 1 do
  begin
    var C := LHost.Controls[I];
    if (C <> Self) and (C <> FBackdrop) and C.Enabled then
    begin
      C.Enabled := False;
      C.FreeNotification(Self);
      FDisabled.Add(C);
    end;
  end;

  FBackdrop.Visible := True;
  FBackdrop.BringToFront;
  Align := alNone;
  Recenter;
  Visible := True;
  BringToFront;

  FModalResult := mrNone;
  FOpen := True;
  var LFirst := FindNextControl(nil, True, True, False);
  { 주의: 폼이 아직 안 보이면(FormCreate 에서 띄우는 경우) SetFocus 는 예외다 — 받을 수 있을 때만 준다. }
  if Assigned(LFirst) then
  begin
    FocusIfPossible(LFirst);
  end;

  if Assigned(FOnOpen) then
  begin
    FOnOpen(Self);
  end;
end;

{ 결과가 있으면 닫는다. 막혔으면 결과를 지우고 False. }
function TInlineDialog.TryFinish: Boolean;
begin
  Result := False;
  if not FOpen or (FModalResult = mrNone) then
  begin
    Exit;
  end;

  var LCanClose := True;
  if Assigned(FOnCloseQuery) then
  begin
    FOnCloseQuery(Self, FModalResult, LCanClose);
  end;

  if not LCanClose then
  begin
    FModalResult := mrNone;
    Exit;
  end;

  FOpen := False;
  Visible := False;
  for var C in FDisabled do
  begin
    C.RemoveFreeNotification(Self);
    C.Enabled := True;
  end;

  FDisabled.Clear;
  FreeAndNil(FBackdrop);
  if Assigned(FPrevFocus) then
  begin
    FPrevFocus.RemoveFreeNotification(Self);
    FocusIfPossible(FPrevFocus);

    FPrevFocus := nil;
  end;

  if Assigned(FOnClose) then
  begin
    FOnClose(Self);
  end;

  var LDone := FOnDone;
  FOnDone := nil;
  if Assigned(LDone) then
  begin
    LDone(FModalResult);
  end;

  Result := True;
end;

function TInlineDialog.ShowModal: TModalResult;
begin
  if FOpen then
  begin
    raise EInvalidOperation.CreateFmt('%s: already open', [Name]);
  end;

  FModal := True;
  DoOpen;
  var LAlive := True;
  FAlive := @LAlive;
  try
    repeat
      Application.HandleMessage;
      { 이 대화상자(또는 폼)가 사라졌다 — 필드를 읽지 않는다. }
      if not LAlive then
      begin
        Exit(mrCancel);
      end;

      if Application.Terminated and (FModalResult = mrNone) then
      begin
        FModalResult := mrCancel;
      end;
    until TryFinish;

    Result := FModalResult;
  finally
    if LAlive then
    begin
      FAlive := nil;
      FModal := False;
    end;
  end;
end;

procedure TInlineDialog.Open(const AOnClose: TProc<TModalResult>);
begin
  if FOpen then
  begin
    raise EInvalidOperation.CreateFmt('%s: already open', [Name]);
  end;

  FModal := False;
  FOnDone := AOnClose;
  DoOpen;
end;

procedure TInlineDialog.Close(AResult: TModalResult);
begin
  SetModalResult(AResult);
end;

procedure TInlineDialog.SetModalResult(AValue: TModalResult);
begin
  FModalResult := AValue;
  { 기다리지 않는 쪽은 한 박자 뒤에 닫는다 — 단추 핸들러가 끝난 뒤에야 「검증 후 거부(mrNone)」가 반영된다.
    주의: 클로저를 넘기지 않고 자기 창에 메시지를 보낸다 — 그 사이 사라지면 메시지도 함께 사라진다. }
  if FOpen and not FModal and (AValue <> mrNone) then
  begin
    { 폼이 아직 안 보이면 창이 없다 — 만들어서 보낸다. }
    HandleNeeded;
    PostMessage(Handle, WM_SC_CLOSE_CHECK, 0, 0);
  end;
end;

procedure TInlineDialog.SetScopeModalResult(AValue: TModalResult);
begin
  SetModalResult(AValue);
end;

procedure TInlineDialog.WMSCCloseCheck(var Message: TMessage);
begin
  TryFinish;
end;

procedure TInlineDialog.CMDialogKey(var Message: TCMDialogKey);
begin
  inherited;
  { 안에 Cancel 단추가 없으면 Esc 는 취소다. }
  if FOpen and (Message.Result = 0) and (Message.CharCode = VK_ESCAPE) then
  begin
    SetModalResult(mrCancel);
    Message.Result := 1;
  end;
end;
{$ENDREGION}

function TInlineBackdrop.AutomationKind: TAutomationKind;
begin
  Result := akDecoration;
end;

end.
