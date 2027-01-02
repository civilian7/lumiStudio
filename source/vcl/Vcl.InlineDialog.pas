/// <summary>
///   In-form dialog: drawn on a form (or a panel in it) and shown like a dialog.
/// </summary>
/// <remarks>
///   The official replacement for legacy code that put a panel on a form and switched it on and off with
///   <c>Visible</c> to use it like a dialog. That trick spread because it can be drawn right there in the designer —
///   that convenience is kept and only the behavior is made dialog-like:
///   <list type="bullet">
///     <item>At design time it is a panel. At run time it starts hidden.</item>
///     <item>When shown it darkens the parent (where it was placed) and appears centered. Other controls of the
///       parent receive no input — placed on a form, the whole form (except the caption bar of a borderless form, so
///       the window can be moved and resized); placed on one screen of a workspace, only that screen is blocked and
///       other tabs work as usual.</item>
///     <item>Esc cancels (a Cancel button inside takes precedence). Enter is the Default button inside.</item>
///     <item>The <c>ModalResult</c> of <c>TButton</c>/<c>TDialogFooter</c> buttons inside is received by this dialog,
///       not the form (<see cref="IModalScope"/>).</item>
///   </list>
///   <c>ShowModal</c> waits until there is a result (messages keep running). To not wait, use <c>Open(callback)</c>.
///   Warning: rejection after validation is done with the dialog's <c>ModalResult</c> — in the handler
///     <c>dlgX.ModalResult := mrNone</c> (not the form's <c>ModalResult</c>). Blocking with <c>OnCloseQuery</c> also works.
///   Warning: VCL <c>TButton</c> does not know this contract — it sets the form's <c>ModalResult</c>. Use platform buttons inside.
///   Warning: controls outside the parent (other panels of the same form) are not blocked — the blocked range is
///     where it was placed.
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
  /// <summary>Asks before closing. <c>ACanClose := False</c> leaves it open.</summary>
  TInlineDialogCloseQuery = procedure(Sender: TObject; AResult: TModalResult; var ACanClose: Boolean) of object;

  /// <summary>In-form dialog. It is drawn like a panel and shown like a dialog.</summary>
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
    procedure CloseAnyway;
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
    /// <summary>Shows it and waits until there is a result.</summary>
    /// <returns>The closing result. <c>mrCancel</c> if the form disappears first or the app ends.</returns>
    function ShowModal: TModalResult;
    /// <summary>Shows it and returns at once. When closed, <paramref name="AOnClose"/> receives the result.</summary>
    procedure Open(const AOnClose: TProc<TModalResult> = nil);
    /// <summary>Gives a result and closes (<c>OnCloseQuery</c> may block it).</summary>
    procedure Close(AResult: TModalResult = mrCancel);
    /// <summary>Whether it is up.</summary>
    property IsOpen: Boolean read FOpen;
    /// <summary>The result. Assigning a value other than <c>mrNone</c> closes it: a button's <c>ModalResult</c> comes here.</summary>
    property ModalResult: TModalResult read FModalResult write SetModalResult;
  published
    /// <summary>Darkness of the cover (0 to 255).</summary>
    property BackdropOpacity: Byte read FBackdropOpacity write FBackdropOpacity default 96;
    /// <summary>Asks before closing.</summary>
    property OnCloseQuery: TInlineDialogCloseQuery read FOnCloseQuery write FOnCloseQuery;
    /// <summary>After showing.</summary>
    property OnOpen: TNotifyEvent read FOnOpen write FOnOpen;
    /// <summary>After closing.</summary>
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Base.Forms,
  Vcl.Forms;
{$ENDREGION}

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
    { Paint 는 GDI(Canvas)로 그린다 — 알리지 않으면 창 없는 컨트롤이라 화면에 아무것도 나오지 않는다. }
    function PaintsWithGdi: Boolean; override;
    procedure Resize; override;
  public
    OnResized: TNotifyEvent;
    destructor Destroy; override;
    procedure Capture(AHost: TWinControl; const AArea: TRect; AOpacity: Byte);

  public
    function AutomationKind: TAutomationKind; override;
  end;

{$REGION 'TInlineBackdrop'}
destructor TInlineBackdrop.Destroy;
begin
  FShot.Free;
  inherited;
end;

{ AHost 의 AArea 자리에 지금 보이는 그림을 ATarget 에 담는다. }
procedure TakePicture(AHost: TWinControl; const AArea: TRect; ATarget: TBitmap);
begin
  { 주의: 화면 DC 에서 베끼지 않는다 — 위에 겹친 다른 창까지 찍힌다. 최상위 창이 스스로 그린 것을 받아 이 자리만 잘라 낸다.
    주의: 판(AHost)의 Handle 로 찍지 않는다 — 창 없는 컨트롤의 Handle 은 메시지 전용 창이라 빈 그림이 나온다. }
  var LForm := GetParentForm(AHost);
  if not Assigned(LForm) or not LForm.HandleAllocated then
  begin
    Exit;
  end;

  var LFull := TBitmap.Create;
  try
    LFull.PixelFormat := pf32bit;
    LFull.SetSize(LForm.ClientWidth, LForm.ClientHeight);
    if PrintWindow(LForm.Handle, LFull.Canvas.Handle, PW_CLIENTONLY or PW_RENDERFULLCONTENT) then
    begin
      var LCorner := LForm.ScreenToClient(AHost.ClientToScreen(AArea.TopLeft));
      BitBlt(ATarget.Canvas.Handle, 0, 0, AArea.Width, AArea.Height, LFull.Canvas.Handle, LCorner.X, LCorner.Y, SRCCOPY);
    end;
  finally
    LFull.Free;
  end;
end;

procedure TInlineBackdrop.Capture(AHost: TWinControl; const AArea: TRect; AOpacity: Byte);
begin
  FreeAndNil(FShot);
  var LW := AArea.Width;
  var LH := AArea.Height;
  var LRgb := ColorToRGB(AHost.Brush.Color);
  FDim := RGB(GetRValue(LRgb) * (255 - AOpacity) div 255, GetGValue(LRgb) * (255 - AOpacity) div 255,
    GetBValue(LRgb) * (255 - AOpacity) div 255);
  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  FShot := TBitmap.Create;
  FShot.PixelFormat := pf32bit;
  FShot.Canvas.Brush.Color := AHost.Brush.Color;   { 못 찍은 자리는 판의 색이다 }
  FShot.SetSize(LW, LH);
  TakePicture(AHost, AArea, FShot);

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

function TInlineBackdrop.PaintsWithGdi: Boolean;
begin
  Result := True;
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
{ 덮지도 막지도 않을 창 크롬 — 테두리 없는 폼의 캡션바. 덮으면 띄운 동안 창을 옮기거나 최소화할 수 없다. }
function WindowChrome(AHost: TWinControl): TControl;
begin
  Result := nil;
  if AHost is TFramelessForm then
  begin
    Result := TFramelessForm(AHost).CaptionBar;
  end;

  if Assigned(Result) and not (Result.Visible and (Result.Parent = AHost) and (Result.Align = alTop)) then
  begin
    Result := nil;
  end;
end;

constructor TInlineDialog.Create(AOwner: TComponent);
begin
  inherited;
  FBackdropOpacity := 96;
  FDisabled := TList<TControl>.Create;
  { 코드로 만들면 Loaded 가 불리지 않는다 — 실행 중에는 처음부터 숨겨 두어야 띄우기 전에 패널로 드러나지 않는다. }
  if not (csDesigning in ComponentState) then
  begin
    Visible := False;
  end;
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

  { 덮개가 있으면 덮개(크롬을 뺀 자리)의 가운데. }
  var LArea := Parent.ClientRect;
  if Assigned(FBackdrop) then
  begin
    LArea := FBackdrop.BoundsRect;
  end;

  SetBounds(LArea.Left + (LArea.Width - Width) div 2, LArea.Top + (LArea.Height - Height) div 2, Width, Height);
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
  { 밀린 그리기를 먼저 끝낸다 — 아직 안 그려진 자리는 옛 그림으로 찍힌다. }
  if Assigned(LForm) and LForm.HandleAllocated then
  begin
    LForm.Update;
  end;

  var LChrome := WindowChrome(LHost);
  var LArea := LHost.ClientRect;
  if Assigned(LChrome) then
  begin
    LArea.Top := LChrome.BoundsRect.Bottom;
  end;

  { 덮개를 부모에 붙이기 전에 찍는다. }
  var LBackdrop := TInlineBackdrop.Create(Self);
  LBackdrop.Capture(LHost, LArea, FBackdropOpacity);
  LBackdrop.Parent := LHost;
  LBackdrop.SetBounds(LArea.Left, LArea.Top, LArea.Width, LArea.Height);
  LBackdrop.Anchors := [akLeft, akTop, akRight, akBottom];
  LBackdrop.OnResized := BackdropResized;
  FBackdrop := LBackdrop;
  FBackdrop.FreeNotification(Self);

  { 부모의 다른 컨트롤은 입력을 받지 않게 — 키보드(Tab·단축 단추)까지 막으려면 가리는 것만으로는 모자란다. }
  FDisabled.Clear;
  for var I := 0 to LHost.ControlCount - 1 do
  begin
    var C := LHost.Controls[I];
    if (C <> Self) and (C <> FBackdrop) and (C <> LChrome) and C.Enabled then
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

  { 취소로 닫힌다: 치다 만 데이터 칸을 떠나며 확인하거나 쓰지 않는다 }
  if FModalResult in [mrCancel, mrClose, mrAbort] then
  begin
    DropAllTyped;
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

{ cancelled without OnCloseQuery: an exception goes through ShowModal, and the backdrop is not to stay }
procedure TInlineDialog.CloseAnyway;
begin
  var LAsk := FOnCloseQuery;
  FOnCloseQuery := nil;
  try
    FModalResult := mrCancel;
    TryFinish;
  finally
    FOnCloseQuery := LAsk;
  end;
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
  var LTester := CurrentModalTester;
  try
    { OnOpen may have closed it }
    if Assigned(LTester) and (FModalResult = mrNone) then
      try
        LTester.Opened(Self);
      except
        CloseAnyway;
        raise;
      end;

    repeat
      if Assigned(LTester) and LAlive and (LTester = ModalTester) then
        try
          LTester.Wait(Self);
        except
          if LAlive then
            CloseAnyway;
          raise;
        end
      else if LAlive then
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
