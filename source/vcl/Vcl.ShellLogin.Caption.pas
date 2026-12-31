/// <summary>
///   Login item in the caption bar: a "Log in" button when logged out, an avatar (a single circle) when logged in.
/// </summary>
/// <remarks>
///   <para>Warning: it does not know the login method. Pressing the button shows the registered login window
///   class (<see cref="TLoginDialogClass"/>) and applies its result, and changes outside the window
///   (<see cref="TLoginCaption.SignedIn"/>, <see cref="TLoginCaption.SignedOut"/>), to the button. For methods such
///   as account server login, that window and its companion object call these two methods.</para>
///   <para>Warning: pressing the avatar shows a card-style popup, not a menu. Without registration it shows
///   the default card (large avatar, name, email, action buttons, log out); if the app registers
///   <see cref="TLoginCaption.PopupFactory"/>, that popup. To add just a line or two,
///   <see cref="TLoginCaption.AddPopupAction"/>.</para>
///   <para>Warning: the popup is rebuilt every time it opens, so old text does not remain after a name
///   change.</para>
///   <para>Warning: it can be placed on any platform form (<c>TCustomForm</c>); <c>TMainForm</c> only creates it through
///   the builder's <c>Caption.Login</c>.</para>
/// </remarks>
unit Vcl.ShellLogin.Caption;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  Vcl.WinControls,
  System.Async,
  Vcl.TitleBarCtrls,
  Vcl.Forms,
  Vcl.ShellLogin;
{$ENDREGION}

type
  /// <summary>The app's hand that builds the content of the popup shown when the avatar is pressed.</summary>
  /// <param name="AClose">Hand closing the popup; called by buttons in the content.</param>
  /// <returns>Control to put in the popup. Create it without a parent and pass it: the popup owns it and
  ///   frees it on close. Size it on the 96DPI basis (scaled to the monitor where the popup appears).</returns>
  TLoginPopupFactory = reference to function(const AClose: TProc): TWinControl;

  /// <summary>Owns the caption bar login item. The Owner is the form.</summary>
  TLoginCaption = class(TComponent)
  private type
    TPopupAction = record
      Caption: string;
      Proc: TProc;
    end;
  private
    FActions: TArray<TPopupAction>;
    FAuthenticate: TLoginAuthenticateFunc;
    FDialogClass: TLoginDialogClass;
    FEnabled: Boolean;
    FForm: TCustomForm;
    FItem: TCaptionButtonItem;
    FLive: IAliveToken;
    FManageUrl: string;
    FPopupFactory: TLoginPopupFactory;
    FSignedIn: Boolean;
    FSignInHint: string;
    FShowName: Boolean;
    FOnSignInRequest: TNotifyEvent;
    FUser: TLoginUser;
    FVisible: Boolean;

    FOnLogout: TNotifyEvent;
    FOnSignedIn: TNotifyEvent;
    FOnSignedOut: TNotifyEvent;
    procedure ItemClick(ASender: TObject);
    procedure SetEnabled(const AValue: Boolean);
    procedure SetSignInHint(const AValue: string);
    procedure SetVisible(const AValue: Boolean);
    procedure SetShowName(const AValue: Boolean);
    procedure SyncItem;
  public
    /// <summary>Puts the item on the caption bar.</summary>
    /// <param name="AForm">Form to put it on (becomes the Owner).</param>
    /// <param name="ADialogClass">Window shown on "Log in". The default window
    /// (<see cref="TPasswordLoginDialog"/>) if nil.</param>
    /// <param name="AAuthenticate">Verification hand of the default window. May be empty if another window is
    /// registered.</param>
    /// <exception cref="EArgumentNilException">Default window without a verification hand: no button that lets any
    /// name through is made.</exception>
    /// <remarks>Warning: <c>cbaRight</c> items stack in reverse of the order added: it stands to the left of items
    /// already on the form (gear, '?').</remarks>
    constructor Create(AForm: TCustomForm; ADialogClass: TLoginDialogClass;
      const AAuthenticate: TLoginAuthenticateFunc); reintroduce;
    /// <summary>Removes the item.</summary>
    destructor Destroy; override;

    /// <summary>Adds one action button to the default card: above log out, below account management.</summary>
    /// <param name="ACaption">Button text.</param>
    /// <param name="AProc">What to do when pressed: called after the popup closes.</param>
    /// <remarks>Warning: not used if <see cref="PopupFactory"/> is registered.</remarks>
    procedure AddPopupAction(const ACaption: string; const AProc: TProc);
    /// <summary>Builds the default card: also call it when a registered popup wants to wrap the default card.</summary>
    /// <param name="AClose">Hand with which buttons in the card close the popup.</param>
    /// <returns>Card created without a parent. The popup owns it.</returns>
    function  CreateDefaultPopup(const AClose: TProc): TWinControl;
    /// <summary>Requests logout: the card's "Log out" calls it.</summary>
    /// <remarks>If <see cref="OnLogout"/> is assigned, only it is called (that side calls <see cref="SignedOut"/>
    ///   after actually logging out). Otherwise <see cref="SignedOut"/> at once.</remarks>
    procedure Logout;
    /// <summary>Shows a popup below the avatar: the registered one if any, else the default card.</summary>
    procedure ShowPopup;
    /// <summary>Shows the registered login window and calls <see cref="SignedIn"/> if login succeeds.</summary>
    procedure SignIn;
    /// <summary>Announces the logged-in state: the button becomes an avatar.</summary>
    /// <param name="ADisplayName">Display name.</param>
    /// <param name="AEmail">Email. May be empty.</param>
    /// <remarks>Warning: may be called several times (only the name is redrawn). <see cref="OnSignedIn"/> fires once
    /// when changing from logged out to logged in.</remarks>
    procedure SignedIn(const ADisplayName, AEmail: string);
    /// <summary>Announces the logged-out state: the avatar returns to the "Log in" button.</summary>
    /// <remarks>Warning: <see cref="OnSignedOut"/> fires only when changing from logged in to logged out.</remarks>
    procedure SignedOut;

    /// <summary>Login window class shown when "Log in" is pressed.</summary>
    property DialogClass: TLoginDialogClass read FDialogClass;
    /// <summary>Whether the caption bar item can be pressed. Default True.</summary>
    /// <remarks>Off, the item is shown dimmed and pressing it opens no window or popup: use it to show that the
    ///   feature exists but not allow it. This value stays as is when the login state changes.</remarks>
    property Enabled: Boolean read FEnabled write SetEnabled;
    /// <summary>Whether logged in.</summary>
    property IsSignedIn: Boolean read FSignedIn;
    /// <summary>Caption bar item. Use only to change position or appearance further.</summary>
    property Item: TCaptionButtonItem read FItem;
    /// <summary>Web address for account management. If empty, the "Manage account" button is omitted from the default
/// card.</summary>
    property ManageUrl: string read FManageUrl write FManageUrl;
    /// <summary>Warning: once registered, pressing the avatar shows the popup it builds instead of the default
/// card.</summary>
    property PopupFactory: TLoginPopupFactory read FPopupFactory write FPopupFactory;
    /// <summary>Tooltip description line of the logged-out "Log in" button. Title only if empty.</summary>
    property SignInHint: string read FSignInHint write SetSignInHint;
    /// <summary>The logged-in user. Empty when logged out.</summary>
    property User: TLoginUser read FUser;
    /// <summary>Whether the caption bar item is shown. Default True.</summary>
    property Visible: Boolean read FVisible write SetVisible;

    /// <summary>The card's "Log out": if assigned, that side does the actual logout and calls
/// <see cref="SignedOut"/>.</summary>
    property OnLogout: TNotifyEvent read FOnLogout write FOnLogout;
    /// <summary>Became logged in.</summary>
    property OnSignedIn: TNotifyEvent read FOnSignedIn write FOnSignedIn;
    /// <summary>Became logged out.</summary>
    property OnSignedOut: TNotifyEvent read FOnSignedOut write FOnSignedOut;
    /// <summary>
    ///   Called instead of the login window when "Log in" is pressed: for when the app (business shell) shows its own
    ///   login window (<c>ILoginView</c>).
    ///   When login succeeds, the app calls <see cref="SignedIn"/>.
    /// </summary>
    property OnSignInRequest: TNotifyEvent read FOnSignInRequest write FOnSignInRequest;
    /// <summary>
    ///   Whether to show the name and ▾ beside the avatar after login. Default False (a single circle; the name is in
    ///   the tooltip and card). Turn it on for screens where who is using it must always be visible, like business
    ///   apps.
    /// </summary>
    property ShowName: Boolean read FShowName write SetShowName;
  end;

resourcestring
  SLoginCaptionSignInItem = '로그인';
  SLoginCaptionManageButton = '계정 관리';
  SLoginCaptionLogoutButton = '로그아웃';
  SLoginCaptionAccountKeyFormat = '계정: %s';

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.UITypes,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.ButtonTypes,     { bvSubtle }
  Vcl.Direct2D,
  Vcl.HintWindow,      { HintText }
  Vcl.Labels,
  Vcl.Panel,
  Vcl.PopupControl,
  Vcl.Themes,
  System.ShellExecute,
  System.Lang,
  Vcl.ControlEvents;
{$ENDREGION}

{ 아바타 머리글자 — 이름의 첫 글자. 주의: UTF-16 한 단위가 아니라 한 글자다 — 확장 한자·이모지로 시작하면 서로게이트
  반쪽이 깨진 글자로 그려졌다. 앞 공백은 건너뛴다(빈 원이 됐다). }
function AvatarInitial(const AName: string): string;
begin
  var LName := AName.Trim;
  if LName = '' then
  begin
    Exit('');
  end;

  if (Length(LName) >= 2) and LName.Chars[0].IsHighSurrogate and LName.Chars[1].IsLowSurrogate then
  begin
    Result := LName.Substring(0, 2);
  end
  else
  begin
    Result := LName.Substring(0, 1).ToUpper;
  end;
end;

const
  { 기본 카드 — 96DPI 기준 논리값(팝업이 뜰 모니터의 배율로 맞춘다). }
  CARD_W = 280;
  CARD_PAD = 16;
  AVATAR_SIZE = 56;
  AVATAR_FONT_SIZE = 20;
  NAME_H = 24;
  LINE_H = 20;
  ACTION_H = 32;
  ACTION_GAP = 6;

type
  { 기본 카드의 큰 아바타 — 캡션바와 같은 색·같은 머리글자. }
  TLoginAvatar = class(TCustomControl)
  private
    FKey: string;
    FText: string;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    procedure Setup(const AText, AKey: string);

  public
    function AutomationKind: TAutomationKind; override;
  end;

{$REGION 'TLoginAvatar'}

procedure TLoginAvatar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 원 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 귀퉁이에 직전 내용이 남는다. }
  ACanvas.Clear(ParentBgColor);
  ACanvas.FillEllipse(ClientRect, AvatarColor(FKey));

  if FText <> '' then
  begin
    ACanvas.SetFont(Font.Name, Font.Size, True, False);
    { 주의: 패딩 0·트리밍 끔 — 원 안이 좁아 기본값이면 머리글자가 「…」로 잘린다. }
    ACanvas.DrawTextRect(ClientRect, FText, taCenter, clWhite, 1.0, 0, False);
  end;
end;

procedure TLoginAvatar.Setup(const AText, AKey: string);
begin
  FText := AText;
  FKey := AKey;
  Invalidate;
end;

{$ENDREGION}

{$REGION 'TLoginCaption'}

constructor TLoginCaption.Create(AForm: TCustomForm; ADialogClass: TLoginDialogClass;
  const AAuthenticate: TLoginAuthenticateFunc);
begin
  if not Assigned(ADialogClass) then
  begin
    ADialogClass := TPasswordLoginDialog;
  end;

  { 주의: 기본 창에 확인 손이 없으면 단추를 만들지 않고 <b>멈춘다</b> — 비활성 단추로 두면 「왜 안 눌리지」를
    배포 뒤에야 알게 되고, 확인 없이 통과시키면 아무 이름이나 로그인된다. 빌더가 이 조합을 막지만
    컴포넌트를 직접 만드는 길도 같은 규칙이어야 한다. }
  if (ADialogClass = TPasswordLoginDialog) and not Assigned(AAuthenticate) then
  begin
    raise EArgumentNilException.Create(SRes(@SLoginAuthenticateMissing));
  end;

  inherited Create(AForm);

  FForm := AForm;
  FDialogClass := ADialogClass;
  FAuthenticate := AAuthenticate;
  FLive := TAsync.NewAliveToken;
  FEnabled := True;
  FVisible := True;

  FItem := FForm.CaptionButtons.Add(SRes(@SLoginCaptionSignInItem), 'user', caCustom);
  FItem.Align := cbaRight;
  FItem.OnClick := ItemClick;

  SyncItem;
end;

destructor TLoginCaption.Destroy;
begin
  FLive.Alive := False;

  { 주의: 항목이 이 객체의 메서드(OnClick)를 쥐고 있다 — 걷는다. 폼이 파괴 중이어도 된다: 폼은 캡션
    항목 컬렉션을 소유 컴포넌트보다 <b>뒤에</b> 풀고(Vcl.Forms 소멸자), 캡션바는 제 소멸자에서 컬렉션의
    변경 통지를 끊는다(Vcl.TitleBarCtrls 소멸자) — 어느 차례로 풀려도 해제된 것을 부르지 않는다. }
  if Assigned(FItem) then
  begin
    FItem.OnClick := nil;
    FItem.Free;
  end;

  FItem := nil;

  inherited;
end;

procedure TLoginCaption.AddPopupAction(const ACaption: string; const AProc: TProc);
begin
  var LAction: TPopupAction;
  LAction.Caption := ACaption;
  LAction.Proc := AProc;
  FActions := FActions + [LAction];
end;

function TLoginCaption.CreateDefaultPopup(const AClose: TProc): TWinControl;
{ 주의: 클로저가 캡처하므로 var 블록이다. }
var
  LClose: TProc;
  LLive: IAliveToken;
  LManageUrl: string;
  LSelf: TLoginCaption;

  { 단추 하나 — 누르면 팝업을 닫고, 닫힌 <b>뒤</b>에 할 일을 한다(팝업의 모달 고리가 풀린 다음).
    주의: 닫는 손·표식을 인자로 받는다 — 중첩 루틴 안의 익명 메서드는 바깥 루틴의 지역변수를 캡처하지
      못한다(E2555). 인자를 이 루틴의 지역변수로 옮겨 캡처한다. }
  function AddAction(AParent: TPanel; var AY: Integer; const AName, ACaption: string;
    AVariant: TButtonVariant; const AProc, ACloseProc: TProc; const AAlive: IAliveToken): TButton;
  var
    LCloseProc: TProc;
    LAlive: IAliveToken;
    LProc: TProc;
  begin
    LProc := AProc;
    LCloseProc := ACloseProc;
    LAlive := AAlive;
    Result := AParent.AddControl<TButton>(AName, ACaption, CARD_PAD, AY, CARD_W - CARD_PAD * 2, ACTION_H);
    Result.Variant := AVariant;
    Result.OnClick := MapEvent(Result,
      procedure(ASender: TObject)
      begin
        LCloseProc();
        TAsync.PostAlive(LAlive,
          procedure
          begin
            LProc();
          end);
      end);
    Inc(AY, ACTION_H + ACTION_GAP);
  end;

begin
  LSelf := Self;
  LClose := AClose;
  LLive := FLive;
  LManageUrl := FManageUrl;

  var LCard := TPanel.Create(nil);
  LCard.Border.Visible := True;
  LCard.Width := CARD_W;

  var LY := CARD_PAD;
  var LName := FUser.DisplayName;

  var LAvatar := LCard.AddControl<TLoginAvatar>('avAccount', '', (CARD_W - AVATAR_SIZE) div 2, LY,
    AVATAR_SIZE, AVATAR_SIZE);
  LAvatar.Font.Size := AVATAR_FONT_SIZE;
  LAvatar.Setup(AvatarInitial(LName), SRes(@SLoginCaptionAccountKeyFormat, [LName]));
  Inc(LY, AVATAR_SIZE + 8);

  var LLblName := LCard.AddControl<TLabel>('lblName', LName, CARD_PAD, LY, CARD_W - CARD_PAD * 2, NAME_H);
  LLblName.AutoSize := False;
  LLblName.Alignment := taCenter;
  LLblName.Font.Style := [fsBold];
  LLblName.SetBounds(CARD_PAD, LY, CARD_W - CARD_PAD * 2, NAME_H);
  Inc(LY, NAME_H);

  if FUser.Email <> '' then
  begin
    var LLblMail := LCard.AddControl<TLabel>('lblEmail', FUser.Email, CARD_PAD, LY,
      CARD_W - CARD_PAD * 2, LINE_H);
    LLblMail.AutoSize := False;
    LLblMail.Alignment := taCenter;
    LLblMail.TextColor := Theme('text.secondary');
    LLblMail.SetBounds(CARD_PAD, LY, CARD_W - CARD_PAD * 2, LINE_H);
    Inc(LY, LINE_H);
  end;

  Inc(LY, CARD_PAD);

  if LManageUrl <> '' then
  begin
    AddAction(LCard, LY, 'btnManage', SRes(@SLoginCaptionManageButton), bvSubtle,
      procedure
      begin
        ShellOpen(LManageUrl);
      end, LClose, LLive);
  end;

  for var I := 0 to High(FActions) do
  begin
    AddAction(LCard, LY, Format('btnAction%d', [I]), FActions[I].Caption, bvSubtle, FActions[I].Proc, LClose, LLive);
  end;

  { 주의: 로그아웃은 늘 맨 아래 — 앱이 더한 단추가 그 아래로 가지 않게 마지막에 붙인다. 팝업이 닫힌 뒤에
    하므로(AddAction) 캡션 항목을 갈아 끼워도 팝업이 쥔 것을 건드리지 않는다. }
  AddAction(LCard, LY, 'btnLogout', SRes(@SLoginCaptionLogoutButton), bvDefault,
    procedure
    begin
      LSelf.Logout;
    end, LClose, LLive);

  LCard.Height := LY - ACTION_GAP + CARD_PAD;

  Result := LCard;
end;

procedure TLoginCaption.ItemClick(ASender: TObject);
begin
  if not FSignedIn then
  begin
    SignIn;

    Exit;
  end;

  ShowPopup;
end;

procedure TLoginCaption.Logout;
begin
  if Assigned(FOnLogout) then
  begin
    FOnLogout(Self);

    Exit;
  end;

  SignedOut;
end;

procedure TLoginCaption.SetEnabled(const AValue: Boolean);
begin
  FEnabled := AValue;

  if Assigned(FItem) then
  begin
    FItem.Enabled := AValue;
  end;
end;

procedure TLoginCaption.SetSignInHint(const AValue: string);
begin
  FSignInHint := AValue;
  SyncItem;
end;

procedure TLoginCaption.SetVisible(const AValue: Boolean);
begin
  FVisible := AValue;

  if Assigned(FItem) then
  begin
    FItem.Visible := AValue;
  end;
end;

procedure TLoginCaption.ShowPopup;
{ 주의: 클로저가 캡처하므로 var 블록이다 — 닫는 손이 팝업을 가리킨다. }
var
  LPopup: TPopupControl;
begin
  { 주의: 폼이 메뉴를 띄울 때 쓰는 바로 그 좌표 — 아바타 바로 아래 왼쪽 모서리다. }
  var LPt: TPoint;

  if not FForm.TryCaptionButtonScreenPos(FItem, LPt) then
  begin
    Exit;
  end;

  LPopup := nil;

  var LClose: TProc :=
    procedure
    begin
      if Assigned(LPopup) then
      begin
        LPopup.ClosePopup;
      end;
    end;

  var LContent: TWinControl;

  if Assigned(FPopupFactory) then
  begin
    LContent := FPopupFactory(LClose);
  end
  else
  begin
    LContent := CreateDefaultPopup(LClose);
  end;

  if not Assigned(LContent) then
  begin
    Exit;
  end;

  { 팝업이 내용을 부모로 품고, 풀릴 때 함께 푼다. ShowAt 은 닫힐 때까지 돈다(모달 고리). }
  LPopup := TPopupControl.CreatePopup(LContent);
  try
    LPopup.ShowAt(LPt.X, LPt.Y);
  finally
    FreeAndNil(LPopup);
  end;
end;

procedure TLoginCaption.SignedIn(const ADisplayName, AEmail: string);
begin
  var LWas := FSignedIn;

  FSignedIn := True;
  FUser.DisplayName := ADisplayName;
  FUser.Email := AEmail;
  SyncItem;

  if not LWas and Assigned(FOnSignedIn) then
  begin
    FOnSignedIn(Self);
  end;
end;

procedure TLoginCaption.SignedOut;
begin
  var LWas := FSignedIn;

  FSignedIn := False;
  FUser := Default(TLoginUser);
  SyncItem;

  if LWas and Assigned(FOnSignedOut) then
  begin
    FOnSignedOut(Self);
  end;
end;

procedure TLoginCaption.SignIn;
begin
  if Assigned(FOnSignInRequest) then
  begin
    FOnSignInRequest(Self);
    Exit;
  end;

  var LRequest: TLoginRequest;
  LRequest.Form := FForm;
  LRequest.Authenticate := FAuthenticate;

  var LUser: TLoginUser;

  if FDialogClass.Execute(LRequest, LUser) then
  begin
    SignedIn(LUser.DisplayName, LUser.Email);
  end;
end;

procedure TLoginCaption.SetShowName(const AValue: Boolean);
begin
  FShowName := AValue;
  SyncItem;
end;

procedure TLoginCaption.SyncItem;
begin
  if not Assigned(FItem) then
  begin
    Exit;
  end;

  if not FSignedIn then
  begin
    FItem.Style := cbsButton;
    FItem.IconName := 'user';
    FItem.AvatarText := '';
    FItem.Caption := SRes(@SLoginCaptionSignInItem);

    if FSignInHint <> '' then
    begin
      FItem.Hint := HintText(SRes(@SLoginCaptionSignInItem), FSignInHint);
    end
    else
    begin
      FItem.Hint := SRes(@SLoginCaptionSignInItem);
    end;

    FItem.AccessibleName := SRes(@SLoginCaptionSignInItem);

    Exit;
  end;

  { 주의: <b>로그인 단추처럼 원 하나만</b> —이름과 ▾ 를 캡션바에 늘어놓지 않는다.
    이름·이메일은 툴팁과 누르면 뜨는 카드가 보여 준다. 색은 접근성 이름(「계정: 이름」)에서 정해져
    카드의 큰 아바타와 같은 색이다. }
  var LName := FUser.DisplayName;

  FItem.Style := cbsAvatar;
  FItem.IconName := '';
  FItem.Caption := '';
  if FShowName then
  begin
    FItem.Caption := LName;
  end;

  // 이름을 옆에 보이면 머리글자는 겹친다 — 원 안에는 사람 아이콘(AvatarText 가 비면 그린다).
  if FShowName then
  begin
    FItem.AvatarText := '';
  end
  else
  begin
    FItem.AvatarText := AvatarInitial(LName);
  end;
  FItem.Hint := HintText(LName, FUser.Email);
  FItem.AccessibleName := SRes(@SLoginCaptionAccountKeyFormat, [LName]);
end;

{$ENDREGION}

function TLoginAvatar.AutomationKind: TAutomationKind;
begin
  Result := akImage;
end;

var
  CaptionResStrings: array[0..3] of TResStringItem;

initialization
  CaptionResStrings[0].Res := @SLoginCaptionSignInItem; CaptionResStrings[0].Name := 'SLoginCaptionSignInItem';
  CaptionResStrings[1].Res := @SLoginCaptionManageButton; CaptionResStrings[1].Name := 'SLoginCaptionManageButton';
  CaptionResStrings[2].Res := @SLoginCaptionLogoutButton; CaptionResStrings[2].Name := 'SLoginCaptionLogoutButton';
  CaptionResStrings[3].Res := @SLoginCaptionAccountKeyFormat; CaptionResStrings[3].Name := 'SLoginCaptionAccountKeyFormat';
  RegisterLangStrings('Vcl.ShellLogin.Caption', CaptionResStrings);

finalization
  UnregisterLangStrings(CaptionResStrings);

end.
